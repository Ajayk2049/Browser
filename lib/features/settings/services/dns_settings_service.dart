import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../browser/utils/storage_persistence_helper.dart';

/// Supported DNS-over-HTTPS (DoH) presets and custom mode.
enum DnsProvider {
  system(
    id: 'system',
    label: 'System Default (Off)',
    description: 'Use Android system or network DNS',
    dohUrl: '',
  ),
  cloudflare(
    id: 'cloudflare',
    label: 'Cloudflare (1.1.1.1)',
    description: 'Fast, privacy-first DNS-over-HTTPS',
    dohUrl: 'https://cloudflare-dns.com/dns-query',
  ),
  google(
    id: 'google',
    label: 'Google (8.8.8.8)',
    description: 'Google Public DNS-over-HTTPS',
    dohUrl: 'https://dns.google/dns-query',
  ),
  quad9(
    id: 'quad9',
    label: 'Quad9 (9.9.9.9)',
    description: 'Security-focused DNS with threat blocking',
    dohUrl: 'https://dns.quad9.net/dns-query',
  ),
  adguard(
    id: 'adguard',
    label: 'AdGuard DNS',
    description: 'Blocks ads and trackers at the DNS level',
    dohUrl: 'https://dns.adguard-dns.com/dns-query',
  ),
  custom(
    id: 'custom',
    label: 'Custom DoH',
    description: 'Use a custom https:// DNS-over-HTTPS URL',
    dohUrl: '',
  );

  const DnsProvider({
    required this.id,
    required this.label,
    required this.description,
    required this.dohUrl,
  });

  final String id;
  final String label;
  final String description;
  final String dohUrl;

  static DnsProvider fromId(String? id) => values.firstWhere(
        (v) => v.id == id,
        orElse: () => DnsProvider.system,
      );
}

/// Persistent Secure DNS (DoH) settings synced to GeckoView and DownloadDns.
/// Complies with rules.md §13 and §29.2 (< 200 lines).
class DnsSettingsService extends ChangeNotifier {
  DnsSettingsService._();

  static final DnsSettingsService instance = DnsSettingsService._();

  static const String _fileName = 'dns_settings.json';
  static const MethodChannel _channel = MethodChannel('com.dab/downloader');

  DnsProvider _provider = DnsProvider.system;
  String _customDohUrl = '';
  bool _isInitialized = false;

  DnsProvider get provider => _provider;
  String get customDohUrl => _customDohUrl;
  bool get isInitialized => _isInitialized;

  String get activeDohUrl =>
      _provider == DnsProvider.custom ? _customDohUrl.trim() : _provider.dohUrl;

  String get summaryLabel {
    if (_provider == DnsProvider.custom && _customDohUrl.trim().isNotEmpty) {
      final host = Uri.tryParse(_customDohUrl.trim())?.host;
      return (host != null && host.isNotEmpty) ? 'Custom ($host)' : 'Custom DoH';
    }
    return _provider.label;
  }

  static bool isValidDohUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    return uri != null && uri.scheme.toLowerCase() == 'https' && uri.host.isNotEmpty;
  }

  Future<void> init() async {
    if (_isInitialized) return;
    _isInitialized = true;
    try {
      final content = await StoragePersistenceHelper.readData(_fileName);
      if (content != null && content.trim().isNotEmpty) {
        final decoded = jsonDecode(content) as Map<String, dynamic>;
        _provider = DnsProvider.fromId(decoded['provider'] as String?);
        _customDohUrl = (decoded['customDohUrl'] as String? ?? '').trim();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('DnsSettingsService.init error: $e');
    }
    await syncToNative();
  }

  Future<void> setProvider(DnsProvider next) async {
    if (next == _provider) return;
    _provider = next;
    notifyListeners();
    unawaited(_persist());
    await syncToNative();
  }

  Future<void> setCustomDohUrl(String url) async {
    final trimmed = url.trim();
    _customDohUrl = trimmed;
    if (_provider != DnsProvider.custom) _provider = DnsProvider.custom;
    notifyListeners();
    unawaited(_persist());
    await syncToNative();
  }

  Future<void> syncToNative() async {
    try {
      await _channel.invokeMethod<bool>('setDnsConfig', {
        'provider': _provider.id,
        'dohUrl': activeDohUrl,
      });
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      await StoragePersistenceHelper.writeData(
        _fileName,
        jsonEncode({
          'provider': _provider.id,
          'customDohUrl': _customDohUrl,
        }),
      );
    } catch (e) {
      debugPrint('DnsSettingsService._persist error: $e');
    }
  }
}
