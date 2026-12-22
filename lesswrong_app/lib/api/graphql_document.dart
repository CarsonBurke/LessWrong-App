/// Joins an [operation] with the [fragments] it spreads.
///
/// Models describe their fragments as sets, because GraphQL rejects a document
/// that defines the same fragment twice and most models share the author
/// byline.
String graphqlDocument(String operation, [Set<String> fragments = const {}]) =>
    [operation, ...fragments].join('\n');
