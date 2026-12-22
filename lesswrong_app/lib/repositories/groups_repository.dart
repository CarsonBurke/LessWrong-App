import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/resource/resource.dart';

/// Reads local meetup groups.
class GroupsRepository {
  GroupsRepository(this._cached);

  final CachedApi _cached;

  /// Every active group. There are a few hundred, few enough to filter on the
  /// device.
  Stream<Snapshot<List<LocalGroup>>> watchAll() => _cached
      .watch(
        GraphqlQuery('''
query Groups {
  localgroups(selector: { all: {} }, limit: 1000) {
    results { ${LocalGroup.briefFields} }
  }
}'''),
      )
      .mapData(
        (data) => [
          for (final json
              in data.object('localgroups')?.objects('results') ??
                  const <Json>[])
            if (!json.boolean('inactive')) LocalGroup.fromJson(json),
        ],
      );

  Stream<Snapshot<LocalGroup>> watchGroup(String id) => _cached
      .watch(
        GraphqlQuery(
          '''
query Group(\$id: String!) {
  localgroup(selector: { _id: \$id }) { result { ${LocalGroup.fields} } }
}''',
          fragments: const {UserBrief.fragment},
          variables: {'id': id},
        ),
      )
      .mapData((data) {
        final group = data.object('localgroup')?.object('result');
        if (group == null) throw const NotFoundException();
        return LocalGroup.fromJson(group);
      });
}
