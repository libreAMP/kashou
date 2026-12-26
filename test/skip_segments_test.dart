import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kashou/services/skip_segments.dart';

void main() {
  test('sends a hash prefix and keeps only its own segments', () async {
    late Uri asked;
    final client = MockClient((request) async {
      asked = request.url;
      return http.Response('''[
        {"videoID":"other","segments":[{"actionType":"skip","segment":[0,9]}]},
        {"videoID":"kJQP7kiw5Fk","segments":[
          {"actionType":"skip","segment":[1.5,4]},
          {"actionType":"mute","segment":[5,6]}]}
      ]''', 200);
    });
    final found = await fetchSkipSegments('kJQP7kiw5Fk', client: client);
    expect(asked.pathSegments.last.length, 4);
    expect('$asked', isNot(contains('kJQP7kiw5Fk')));
    expect(found, [
      (from: const Duration(milliseconds: 1500), to: const Duration(seconds: 4))
    ]);
  });
}
