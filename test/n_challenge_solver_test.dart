import 'dart:convert';

import 'package:browser/features/browser/services/n_challenge_solver.dart';
import 'package:flutter_test/flutter_test.dart';

const _videoN = 'AbC_123-xyz';
const _audioN = 'Audio_N-456';
const _videoUrl =
    'https://rr1---sn-test.googlevideo.com/videoplayback?expire=1796&itag=137'
    '&n=$_videoN&ratebypass=yes&sig=ABC123&mime=video%2Fmp4';
const _audioUrl =
    'https://rr1---sn-test.googlevideo.com/videoplayback?expire=1796&itag=140'
    '&n=$_audioN&ratebypass=yes&sig=DEF456&mime=audio%2Fmp4';

String _ejs(Map<String, String> data) => jsonEncode({
      'type': 'result',
      'responses': [
        {'type': 'result', 'data': data},
      ],
      'preprocessed_player': 'cached',
    });

NChallengeSolver _solver({
  required Future<String?> Function(String modules, String call) platform,
  void Function()? onModules,
  void Function()? onPlayer,
  String modules = 'modules',
  String playerUrl = 'https://www.youtube.com/s/player/test/base.js',
  String playerScript = 'player-script',
}) {
  return NChallengeSolver(
    modulesLoader: () async {
      onModules?.call();
      return modules;
    },
    playerUrlLoader: (_) async {
      onPlayer?.call();
      return playerUrl;
    },
    playerScriptLoader: (_) async => playerScript,
    platformSolver: platform,
  );
}

void main() {
  group('NChallengeSolver', () {
    test('without an n parameter it does nothing', () async {
      var modules = 0, player = 0, platform = 0;
      final solver = _solver(
        onModules: () => modules++,
        onPlayer: () => player++,
        platform: (_, _) async {
          platform++;
          return null;
        },
      );
      const url = 'https://rr1---sn-test.googlevideo.com/videoplayback?itag=137&sig=ABC';

      final result = await solver.rewriteUrls('vid12345678', [url]);

      expect(result[url], url);
      expect(modules, 0);
      expect(player, 0);
      expect(platform, 0);
    });

    test('rewrites n and preserves every other signed parameter', () async {
      var calls = 0;
      final solver = _solver(
        platform: (modules, call) async {
          calls++;
          expect(modules, 'modules');
          expect(call, contains('"type":"n"'));
          expect(call, contains(_videoN));
          expect(call, contains('player-script'));
          return _ejs({_videoN: 'solved-video'});
        },
      );

      final result = await solver.rewriteUrl('vid12345678', _videoUrl);

      expect(result, contains('n=solved-video'));
      expect(result, isNot(contains('n=$_videoN')));
      expect(result, contains('sig=ABC123'));
      expect(result, contains('ratebypass=yes'));
      expect(result, contains('mime=video%2Fmp4'));
      expect(result, contains('itag=137'));
      expect(calls, 1);
    });

    test('rewrites video and audio in a resolver result and keeps sizes', () async {
      final solver = _solver(
        platform: (_, _) async => _ejs({
          _videoN: 'solved-video',
          _audioN: 'solved-audio',
        }),
      );

      final picked = await solver.rewritePicked('vid12345678', [
        _videoUrl,
        '80911999',
        _audioUrl,
        '3449447',
      ]);

      expect(picked[0], contains('n=solved-video'));
      expect(picked[1], '80911999');
      expect(picked[2], contains('n=solved-audio'));
      expect(picked[3], '3449447');
    });

    test('solver failure keeps the original URL', () async {
      final solver = _solver(
        platform: (_, _) async => throw StateError('boom'),
      );

      final result = await solver.rewriteUrl('vid12345678', _videoUrl);

      expect(result, _videoUrl);
    });

    test('error response keeps the original URL', () async {
      final solver = _solver(
        platform: (_, _) async => jsonEncode({'type': 'error', 'message': 'nope'}),
      );

      final result = await solver.rewriteUrl('vid12345678', _videoUrl);

      expect(result, _videoUrl);
    });

    test('caches a solved n across calls', () async {
      var calls = 0;
      final solver = _solver(
        platform: (_, _) async {
          calls++;
          return _ejs({_videoN: 'solved-video'});
        },
      );

      await solver.rewriteUrl('vid12345678', _videoUrl);
      final second = await solver.rewriteUrl('vid12345678', _videoUrl);

      expect(second, contains('n=solved-video'));
      expect(calls, 1);
    });

    test('unrelated URLs pass through untouched', () async {
      final solver = _solver(
        platform: (_, _) async => _ejs({_videoN: 'solved-video'}),
      );

      final result = await solver.rewriteUrls(
        'vid12345678',
        [_videoUrl, 'https://example.com/file.zip'],
      );

      expect(result['https://example.com/file.zip'], 'https://example.com/file.zip');
    });
  });
}
