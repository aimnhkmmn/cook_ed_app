import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:cook_ed_app/core/services/api_service.dart';

Map<String, dynamic> _recipeJson() => {
      'id': 'abc',
      'title': 'Garlic Noodles',
      'default_servings': 2,
      'ingredients': [
        {'name': 'Garlic', 'amount': 4, 'unit': 'cloves', 'category': 'Produce'}
      ],
      'instructions': [
        {'step_number': 1, 'instruction': 'Fry garlic.'}
      ],
    };

ApiService _service(Future<http.Response> Function(http.Request) handler) =>
    ApiService(client: MockClient(handler), pollInterval: Duration.zero)..baseUrl = 'http://test';

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

void main() {
  test('ingestVideo polls until done and reports real progress', () async {
    var polls = 0;
    final api = _service((req) async {
      if (req.method == 'POST') return _json({'job_id': 'j1'});
      polls++;
      if (polls < 3) {
        return _json({'state': 'running', 'progress': 0.4 * polls, 'message': 'Step $polls'});
      }
      return _json({'state': 'done', 'progress': 1.0, 'recipe': _recipeJson()});
    });

    final seen = <String>[];
    final recipe = await api.ingestVideo(
      'https://youtu.be/x',
      onProgress: (p, m) => seen.add(m),
    );

    expect(recipe.id, 'abc');
    expect(recipe.title, 'Garlic Noodles');
    expect(seen, containsAllInOrder(['Step 1', 'Step 2', 'Recipe ready!']));
  });

  test('a failed job throws IngestException with the server message (no fake recipe)', () async {
    final api = _service((req) async {
      if (req.method == 'POST') return _json({'job_id': 'j1'});
      return _json({
        'state': 'error',
        'error_code': 'private_video',
        'error': 'This TikTok video is private.',
      });
    });

    expect(
      api.ingestVideo('https://www.tiktok.com/@x/video/1'),
      throwsA(isA<IngestException>()
          .having((e) => e.message, 'message', contains('private'))
          .having((e) => e.code, 'code', 'private_video')),
    );
  });

  test('a rejected link shows the backend detail text', () async {
    final api = _service((req) async => _json({'detail': 'That does not look like a valid link.'}, 400));
    expect(
      api.ingestVideo('nonsense'),
      throwsA(isA<IngestException>().having((e) => e.message, 'message', contains('valid link'))),
    );
  });

  test('an unreachable server explains how to fix it', () async {
    final api = _service((req) async => throw http.ClientException('connection refused'));
    expect(
      api.ingestVideo('https://youtu.be/x'),
      throwsA(isA<IngestException>().having((e) => e.message, 'message', contains('Cannot reach'))),
    );
  });

  test('upload without a file is rejected locally', () {
    final api = _service((req) async => _json({}));
    expect(api.ingestVideoFile(filename: 'a.mp4'), throwsA(isA<IngestException>()));
  });
}
