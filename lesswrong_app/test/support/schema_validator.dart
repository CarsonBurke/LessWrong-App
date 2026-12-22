import 'dart:convert';
import 'dart:io';

import 'package:gql/ast.dart';
import 'package:gql/language.dart' as gql;

typedef _Json = Map<String, dynamic>;

/// Checks GraphQL requests against a snapshot of LessWrong's real schema.
///
/// Covers what actually breaks clients: unknown fields and arguments, missing
/// required arguments, fragments on the wrong type, and variables whose value
/// does not fit the declared input type. Refresh the snapshot with
/// `python3 tool/update_schema.py`.
class SchemaValidator {
  SchemaValidator._(this._types);

  factory SchemaValidator.load() => SchemaValidator._(
    (jsonDecode(File('test/support/schema.json').readAsStringSync()) as Map)
        .cast<String, dynamic>(),
  );

  static const _scalars = {'String', 'Int', 'Float', 'Boolean', 'ID'};

  final _Json _types;

  /// Every problem with the request, or an empty list if the server would
  /// accept it.
  List<String> validate(String document, Map<String, Object?> variables) {
    final errors = <String>[];
    final definitions = gql.parseString(document).definitions;
    final fragments = <String, FragmentDefinitionNode>{};
    for (final fragment in definitions.whereType<FragmentDefinitionNode>()) {
      if (fragments.containsKey(fragment.name.value)) {
        errors.add('Fragment ${fragment.name.value} is defined twice');
      }
      fragments[fragment.name.value] = fragment;
    }

    final usedFragments = <String>{};
    final usedVariables = <String>{};
    for (final operation in definitions.whereType<OperationDefinitionNode>()) {
      final declared = {
        for (final variable in operation.variableDefinitions)
          variable.variable.name.value: _printType(variable.type),
      };
      for (final MapEntry(key: name, value: type) in declared.entries) {
        _checkValue(variables[name], type, '\$$name', errors);
      }
      for (final name in variables.keys) {
        if (!declared.containsKey(name)) {
          errors.add('Variable \$$name is not declared');
        }
      }
      _checkSelections(
        operation.selectionSet,
        operation.type == OperationType.mutation ? 'Mutation' : 'Query',
        _Scope(fragments, declared, usedFragments, usedVariables, errors),
      );
      for (final name in declared.keys) {
        if (!usedVariables.contains(name)) {
          errors.add('Variable \$$name is never used');
        }
      }
    }
    for (final name in fragments.keys) {
      if (!usedFragments.contains(name)) {
        errors.add('Fragment $name is never used');
      }
    }
    return errors;
  }

  void _checkSelections(SelectionSetNode set, String typeName, _Scope scope) {
    final fields =
        (_types[typeName] as _Json?)?['fields'] as _Json? ?? const {};
    for (final selection in set.selections) {
      switch (selection) {
        case FieldNode(name: NameNode(value: '__typename')):
          break;
        case final FieldNode field:
          final definition = fields[field.name.value] as List?;
          if (definition == null) {
            scope.errors.add('$typeName has no field ${field.name.value}');
            continue;
          }
          final path = '$typeName.${field.name.value}';
          _checkArguments(
            field.arguments,
            (definition[1] as Map).cast<String, String>(),
            path,
            scope,
          );
          final child = _baseType(definition[0] as String);
          final isComposite = switch ((_types[child] as _Json)['kind']) {
            'OBJECT' || 'UNION' || 'INTERFACE' => true,
            _ => false,
          };
          final selections = field.selectionSet;
          if (isComposite && selections == null) {
            scope.errors.add('$path needs a selection');
          } else if (!isComposite && selections != null) {
            scope.errors.add('$path is a leaf');
          } else if (selections != null) {
            _checkSelections(selections, child, scope);
          }
        case FragmentSpreadNode(:final name):
          final fragment = scope.fragments[name.value];
          if (fragment == null) {
            scope.errors.add('Fragment ${name.value} is missing');
            continue;
          }
          final target = fragment.typeCondition.on.name.value;
          if (target != typeName) {
            scope.errors.add('${name.value} is on $target, not $typeName');
          }
          scope.usedFragments.add(name.value);
          _checkSelections(fragment.selectionSet, target, scope);
        case InlineFragmentNode(:final typeCondition, :final selectionSet):
          _checkSelections(
            selectionSet,
            typeCondition?.on.name.value ?? typeName,
            scope,
          );
      }
    }
  }

  void _checkArguments(
    List<ArgumentNode> arguments,
    Map<String, String> expected,
    String path,
    _Scope scope,
  ) {
    final given = {
      for (final argument in arguments) argument.name.value: argument.value,
    };
    for (final MapEntry(key: name, value: type) in expected.entries) {
      if (type.endsWith('!') && !given.containsKey(name)) {
        scope.errors.add('$path requires $name');
      }
    }
    for (final MapEntry(key: name, :value) in given.entries) {
      final type = expected[name];
      if (type == null) {
        scope.errors.add('$path has no argument $name');
      } else {
        _checkLiteral(value, type, '$path($name)', scope);
      }
    }
  }

  /// Checks a value written in the document, which may contain variables.
  void _checkLiteral(ValueNode value, String type, String path, _Scope scope) {
    switch (value) {
      case VariableNode(:final name):
        scope.usedVariables.add(name.value);
        final declared = scope.variables[name.value];
        if (declared == null) {
          scope.errors.add('$path uses undeclared \$${name.value}');
        } else if (declared != type &&
            declared != '$type!' &&
            _baseType(type) != 'JSON') {
          scope.errors.add('$path is $type but \$${name.value} is $declared');
        }
      case ObjectValueNode(:final fields):
        final definition = _types[_baseType(type)] as _Json?;
        if (type == 'JSON') return;
        if (definition?['kind'] != 'INPUT_OBJECT') {
          scope.errors.add('$path is not an object');
          return;
        }
        final inputs = definition!['inputs'] as _Json? ?? const {};
        for (final field in fields) {
          final fieldType = inputs[field.name.value] as String?;
          if (fieldType == null) {
            scope.errors.add('$path has no field ${field.name.value}');
          } else {
            _checkLiteral(
              field.value,
              fieldType,
              '$path.${field.name.value}',
              scope,
            );
          }
        }
      default:
        break;
    }
  }

  /// Checks a runtime variable value.
  void _checkValue(
    Object? value,
    String type,
    String path,
    List<String> errors,
  ) {
    if (type.endsWith('!')) {
      if (value == null) {
        errors.add('$path must not be null');
        return;
      }
      _checkValue(value, type.substring(0, type.length - 1), path, errors);
      return;
    }
    if (value == null) return;
    if (type.startsWith('[')) {
      if (value is! List) {
        errors.add('$path must be a list');
        return;
      }
      for (final (index, item) in value.indexed) {
        _checkValue(
          item,
          type.substring(1, type.length - 1),
          '$path[$index]',
          errors,
        );
      }
      return;
    }
    if (_scalars.contains(type)) {
      final fits = switch (type) {
        'String' || 'ID' => value is String,
        'Int' => value is int,
        'Float' => value is num,
        _ => value is bool,
      };
      if (!fits) errors.add('$path must be $type, not ${value.runtimeType}');
      return;
    }
    final definition = _types[type] as _Json?;
    if (definition == null) {
      errors.add('$path has unknown type $type');
      return;
    }
    if (definition['values'] case final List<dynamic> values) {
      if (!values.contains(value)) errors.add('$path cannot be $value');
    }
    if (definition['kind'] == 'INPUT_OBJECT') {
      final inputs = definition['inputs'] as _Json? ?? const {};
      if (value is! Map) {
        errors.add('$path must be an object');
        return;
      }
      for (final MapEntry(key: name, value: fieldType) in inputs.entries) {
        if ((fieldType as String).endsWith('!') && value[name] == null) {
          errors.add('$path requires $name');
        }
      }
      for (final MapEntry(key: name, value: fieldValue) in value.entries) {
        final fieldType = inputs[name] as String?;
        if (fieldType == null) {
          errors.add('$path has no field $name');
        } else {
          _checkValue(fieldValue, fieldType, '$path.$name', errors);
        }
      }
    }
  }

  static String _printType(TypeNode type) => switch (type) {
    NamedTypeNode(:final name, :final isNonNull) =>
      '${name.value}${isNonNull ? '!' : ''}',
    ListTypeNode(type: final inner, :final isNonNull) =>
      '[${_printType(inner)}]${isNonNull ? '!' : ''}',
    _ => throw ArgumentError.value(type, 'type', 'Unknown kind of type'),
  };

  static String _baseType(String type) =>
      type.replaceAll(RegExp(r'[\[\]!]'), '');
}

class _Scope {
  _Scope(
    this.fragments,
    this.variables,
    this.usedFragments,
    this.usedVariables,
    this.errors,
  );

  final Map<String, FragmentDefinitionNode> fragments;
  final Map<String, String> variables;
  final Set<String> usedFragments;
  final Set<String> usedVariables;
  final List<String> errors;
}
