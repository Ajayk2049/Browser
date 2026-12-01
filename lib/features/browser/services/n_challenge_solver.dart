import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
// The EJS modules are not exported by youtube_explode_dart's public API.
// ignore: implementation_imports
import 'package:youtube_explode_dart/src/reverse_engineering/challenges/ejs/ejs.dart';

typedef NModulesLoader = Future<String> Function();
typedef NPlayerUrlLoader = Future<String?> Function(String videoId);
typedef NPlayerScriptLoader = Future<String> Function(String playerUrl);
typedef NPlatformSolver = Future<String?> Function(String modules, String call);

/// Detects YouTube `n` challenges and rewrites URLs with the solved value.
///
/// The EJS modules and player JS are resolved in Dart; execution happens in an
/// isolated offscreen WebView on the Android side. When anything fails the
/// original URL is returned unchanged, so downloads never regress.
class NChallengeSolver {
  static final NChallengeSolver instance = NChallengeSolver();

  static const _channel = MethodChannel('com.dab/downloader');
  static const _webUa =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/127.0.0.0 Safari/537.36';

  final Dio _dio;
  final NModulesLoader _modulesLoader;
  final NPlayerUrlLoader? _playerUrlLoader;
  final NPlayerScriptLoader? _playerScriptLoader;
  final NPlatformSolver _platformSolver;

  final _playerUrls = <String, String?>{};
  final _playerScripts = <String, String>{};
  final _solved = <String, String>{};
  String? _modules;

  NChallengeSolver({
    Dio? dio,
    NModulesLoader? modulesLoader,
    NPlayerUrlLoader? playerUrlLoader,
    NPlayerScriptLoader? playerScriptLoader,
    NPlatformSolver? platformSolver,
  })  : _dio = dio ?? Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
          followRedirects: true,
          validateStatus: (s) => s != null && s < 500,
        )),
        _modulesLoader = modulesLoader ?? EJSBuilder.getJSModules,
        // ignore: prefer_initializing_formals
        _playerUrlLoader = playerUrlLoader,
        // ignore: prefer_initializing_formals
        _playerScriptLoader = playerScriptLoader,
        _platformSolver = platformSolver ?? _solveOnPlatform;

  /// Rewrites indices 0 (video) and 2 (audio) of a resolver result.
  Future<List<String?>> rewritePicked(String videoId, List<String?> picked) async {
    final urls = <String>{};
    for (final i in const [0, 2]) {
      final u = i < picked.length ? picked[i] : null;
      if (u != null && u.isNotEmpty) urls.add(u);
    }
    if (urls.isEmpty) return picked;
    final fixed = await rewriteUrls(videoId, urls);
    final out = List<String?>.from(picked);
    for (final i in const [0, 2]) {
      if (i < out.length && out[i] != null) out[i] = fixed[out[i]] ?? out[i];
    }
    return out;
  }

  /// Returns every input URL mapped to itself or to its `n`-rewritten form.
  Future<Map<String, String>> rewriteUrls(String videoId, Iterable<String> urls) async {
    final list = urls.toList();
    final withN = <String, String>{};
    for (final u in list) {
      final n = _nOf(u);
      if (n != null && n.isNotEmpty) withN[u] = n;
    }
    if (withN.isEmpty) return {for (final u in list) u: u};

    Map<String, String> solved;
    try {
      solved = await _solve(videoId, withN.values.toSet());
    } catch (e) {
      debugPrint('[N] solve failed for $videoId: $e');
      solved = const {};
    }

    final out = <String, String>{};
    for (final u in list) {
      final n = withN[u];
      final value = n == null ? null : solved[n];
      out[u] = (value == null || value.isEmpty) ? u : _replaceN(u, value);
    }
    return out;
  }

  Future<String> rewriteUrl(String videoId, String url) async =>
      (await rewriteUrls(videoId, [url]))[url] ?? url;

  Future<Map<String, String>> _solve(String videoId, Set<String> challenges) async {
    final missing = <String>[];
    final out = <String, String>{};
    for (final challenge in challenges) {
      final cached = _solved['$videoId|$challenge'];
      if (cached != null) {
        out[challenge] = cached;
      } else {
        missing.add(challenge);
      }
    }
    if (missing.isEmpty) return out;

    final playerUrl = await (_playerUrlLoader ?? _fetchPlayerUrl)(videoId);
    if (playerUrl == null || playerUrl.isEmpty) {
      throw StateError('player JS URL not found');
    }
    final playerScript = await (_playerScriptLoader ?? _fetchPlayerScript)(playerUrl);
    final modules = await _loadModules();
    final input = {
      'type': 'player',
      'player': playerScript,
      'requests': [
        {'type': 'n', 'challenges': missing},
      ],
      'output_preprocessed': true,
    };
    final call = 'JSON.stringify(jsc(${jsonEncode(input)}))';
    final raw = await _platformSolver(modules, call)
        .timeout(const Duration(seconds: 45));
    if (raw == null || raw.isEmpty) throw StateError('empty solver response');

    final data = jsonDecode(raw) as Map<String, dynamic>;
    if (data['type'] != 'result') {
      throw StateError('solver error: ${data['message'] ?? data['type']}');
    }
    final responses = data['responses'] as List? ?? const [];
    for (final response in responses) {
      if (response is! Map || response['type'] != 'result') continue;
      final values = response['data'];
      if (values is! Map) continue;
      values.forEach((key, value) {
        if (key is String && value is String && value.isNotEmpty) {
          out[key] = value;
          _solved['$videoId|$key'] = value;
        }
      });
    }
    debugPrint('[N] solved ${out.length}/${challenges.length} for $videoId');
    return out;
  }

  Future<String> _loadModules() async {
    final cached = _modules;
    if (cached != null && cached.isNotEmpty) return cached;
    final loaded = await _modulesLoader();
    if (loaded.isEmpty) throw StateError('empty EJS modules');
    _modules = loaded;
    return loaded;
  }

  String? _nOf(String url) {
    final n = Uri.tryParse(url)?.queryParameters['n'];
    return (n == null || n.isEmpty) ? null : n;
  }

  /// Replaces only the `n` query value so every other signed parameter stays
  /// byte-for-byte as googlevideo issued it.
  String _replaceN(String url, String solved) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.query.isEmpty) return url;
    final parts = uri.query.split('&');
    var changed = false;
    for (var i = 0; i < parts.length; i++) {
      if (parts[i] == 'n' || parts[i].startsWith('n=')) {
        parts[i] = 'n=${Uri.encodeQueryComponent(solved)}';
        changed = true;
      }
    }
    if (!changed) return url;
    return uri.replace(query: parts.join('&')).toString();
  }

  Future<String?> _fetchPlayerUrl(String videoId) async {
    if (_playerUrls.containsKey(videoId)) return _playerUrls[videoId];
    final res = await _dio.get<String>(
      'https://www.youtube.com/watch?v=$videoId',
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': _webUa,
          'Cookie': 'SOCS=CAE=',
          'Accept-Language': 'en-US,en;q=0.9',
        },
      ),
    );
    final html = res.data ?? '';
    final match = RegExp(r'"(?:jsUrl|PLAYER_JS_URL)":"([^"]+)"').firstMatch(html) ??
        RegExp(r'src="(/s/player/[^"]+base\.js)"').firstMatch(html) ??
        RegExp(r'"(/s/player/[^"]+base\.js)"').firstMatch(html);
    var url = match?.group(1)?.replaceAll(r'\/', '/');
    if (url != null && url.startsWith('//')) url = 'https:$url';
    if (url != null && url.startsWith('/')) url = 'https://www.youtube.com$url';
    if (url == null) return null;
    if (_playerUrls.length >= 8) _playerUrls.remove(_playerUrls.keys.first);
    _playerUrls[videoId] = url;
    return url;
  }

  Future<String> _fetchPlayerScript(String playerUrl) async {
    final cached = _playerScripts[playerUrl];
    if (cached != null && cached.isNotEmpty) return cached;
    final res = await _dio.get<String>(
      playerUrl,
      options: Options(
        responseType: ResponseType.plain,
        headers: {'User-Agent': _webUa, 'Cookie': 'SOCS=CAE='},
      ),
    );
    final script = res.data ?? '';
    if (script.isEmpty) throw StateError('empty player script');
    if (_playerScripts.length >= 3) _playerScripts.remove(_playerScripts.keys.first);
    _playerScripts[playerUrl] = script;
    return script;
  }

  static Future<String?> _solveOnPlatform(String modules, String call) =>
      _channel.invokeMethod<String>('solveNChallenge', {
        'modules': modules,
        'call': call,
      });
}
