import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/json.dart';

/// One reader's answer to a [PredictionQuestion].
class Prediction extends Equatable {
  const Prediction({
    required this.percent,
    required this.name,
    this.userId,
    this.userSlug,
  });

  factory Prediction.fromJson(Json json) {
    final creator = json.object('creator') ?? const {};
    final user = creator.object('lwUser');
    return Prediction(
      percent: (json['prediction'] as num).toDouble(),
      name: user?.stringOrNull('displayName') ?? creator.string('displayName'),
      userId: user?.stringOrNull('_id') ?? creator.stringOrNull('sourceUserId'),
      userSlug: user?.stringOrNull('slug'),
    );
  }

  final double percent;
  final String name;
  final String? userId;
  final String? userSlug;

  @override
  List<Object?> get props => [percent, name, userId, userSlug];
}

/// A question answered with probabilities, embedded in a post.
class PredictionQuestion extends Equatable {
  const PredictionQuestion({required this.title, this.predictions = const []});

  factory PredictionQuestion.fromJson(Json json) => PredictionQuestion(
    title: json.string('title'),
    predictions: [
      // Withdrawn predictions stay in the list, without a number.
      for (final prediction in json.objects('predictions'))
        if (prediction['prediction'] != null) Prediction.fromJson(prediction),
    ],
  );

  static const fields = '''
_id title predictions {
  _id prediction
  creator { _id displayName sourceUserId lwUser { _id slug displayName } }
}''';

  final String title;
  final List<Prediction> predictions;

  Prediction? by(String? userId) => userId == null
      ? null
      : predictions.where((entry) => entry.userId == userId).firstOrNull;

  /// How many predictions fall in each tenth, from 0-10% up.
  List<int> get histogram {
    final counts = List.filled(10, 0);
    for (final prediction in predictions) {
      counts[(prediction.percent ~/ 10).clamp(0, 9)]++;
    }
    return counts;
  }

  @override
  List<Object?> get props => [title, predictions];
}
