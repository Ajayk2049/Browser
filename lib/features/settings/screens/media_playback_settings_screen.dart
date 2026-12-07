import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../browser/widgets/browser_toast.dart';
import '../services/browser_behavior_settings_service.dart';
import '../widgets/settings_app_bar.dart';
import '../widgets/settings_group_card.dart';

/// Full-screen settings page for background playback, lockscreen controls, and PiP.
class MediaPlaybackSettingsScreen extends StatefulWidget {
  const MediaPlaybackSettingsScreen({super.key});

  @override
  State<MediaPlaybackSettingsScreen> createState() =>
      _MediaPlaybackSettingsScreenState();
}

class _MediaPlaybackSettingsScreenState extends State<MediaPlaybackSettingsScreen>
    with WidgetsBindingObserver {
  bool _pendingEnableBg = false;
  bool _pendingEnableControls = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    BrowserBehaviorSettingsService.instance.refreshPermissionStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _handleResumePermissions();
    }
  }

  Future<void> _handleResumePermissions() async {
    final service = BrowserBehaviorSettingsService.instance;
    await service.refreshPermissionStatus();
    if (!mounted) return;
    if (_pendingEnableBg && service.notificationsGranted) {
      _pendingEnableBg = false;
      await service.setBackgroundPlayEnabled(true);
    }
    if (_pendingEnableControls && service.notificationsGranted) {
      _pendingEnableControls = false;
      await service.setMediaControlsEnabled(true);
    }
  }

  Future<bool> _ensureNotifications({required bool forBg, required bool forControls}) async {
    final service = BrowserBehaviorSettingsService.instance;
    await service.refreshPermissionStatus();
    if (service.notificationsGranted) return true;

    final granted = await service.requestNotificationPermission();
    if (granted) return true;

    _pendingEnableBg = forBg;
    _pendingEnableControls = forControls;
    if (mounted) {
      BrowserToast.show(
        context,
        message: 'Allow notifications for background play & downloads',
        icon: PhosphorIcons.bell,
        actionLabel: 'Settings',
        onAction: service.openNotificationSettings,
      );
    }
    return false;
  }

  Future<void> _onToggleBackgroundPlay(bool next) async {
    final service = BrowserBehaviorSettingsService.instance;
    if (!next) {
      _pendingEnableBg = false;
      await service.setBackgroundPlayEnabled(false);
      return;
    }
    if (await _ensureNotifications(forBg: true, forControls: false)) {
      _pendingEnableBg = false;
      await service.setBackgroundPlayEnabled(true);
    }
  }

  Future<void> _onToggleMediaControls(bool next) async {
    final service = BrowserBehaviorSettingsService.instance;
    if (!next) {
      _pendingEnableControls = false;
      await service.setMediaControlsEnabled(false);
      return;
    }
    if (await _ensureNotifications(forBg: false, forControls: true)) {
      _pendingEnableControls = false;
      await service.setMediaControlsEnabled(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = BrowserBehaviorSettingsService.instance;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF0C0E14) : const Color(0xFFF8FAFC);
    const headerColor = Color(0xFF64748B);

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: SettingsAppBar(
        title: 'Media & playback',
        showSearch: false,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: ListenableBuilder(
        listenable: service,
        builder: (context, _) {
          final notifOk = service.notificationsGranted;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 32.0),
            children: [
              _buildSectionHeader('PERMISSIONS', headerColor),
              SettingsGroupCard(
                items: [
                  SettingsRowItem(
                    icon: PhosphorIcons.bell,
                    title: 'Notifications (Media & Downloads)',
                    subtitle: notifOk
                        ? 'Allowed for media controls, background play & downloads'
                        : 'Tap to allow notifications across media & downloads',
                    trailing: notifOk
                        ? _buildStatusBadge('Allowed', isDark)
                        : _buildChevron(isDark),
                    onTap: () => _ensureNotifications(forBg: false, forControls: false),
                  ),
                ],
              ),
              const SizedBox(height: 20.0),
              _buildSectionHeader('PLAYBACK & CONTROLS', headerColor),
              SettingsGroupCard(
                items: [
                  SettingsRowItem(
                    icon: PhosphorIcons.headphones,
                    title: 'Background & lockscreen play',
                    subtitle: 'Keep audio and video playing when minimized or locked',
                    trailing: _buildSwitch(
                      service.backgroundPlayEnabled,
                      isDark,
                      _onToggleBackgroundPlay,
                    ),
                    onTap: () => _onToggleBackgroundPlay(!service.backgroundPlayEnabled),
                  ),
                  SettingsRowItem(
                    icon: PhosphorIcons.playCircle,
                    title: 'Media notification controls',
                    subtitle: 'Show playback controls on lockscreen and notifications',
                    trailing: _buildSwitch(
                      service.mediaControlsEnabled,
                      isDark,
                      _onToggleMediaControls,
                    ),
                    onTap: () => _onToggleMediaControls(!service.mediaControlsEnabled),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSectionHeader(String title, Color color) => Padding(
        padding: const EdgeInsets.only(left: 4.0, bottom: 8.0),
        child: Text(
          title,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 11.0,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
            color: color,
          ),
        ),
      );

  Widget _buildChevron(bool isDark) => Icon(
        PhosphorIcons.caretRight,
        size: 18.0,
        color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
      );

  Widget _buildStatusBadge(String label, bool isDark) {
    final bg = isDark ? const Color(0xFF1E2433) : const Color(0xFFF1F5F9);
    final border = isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final textCol = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 3.0),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(fontFamily: 'Inter', fontSize: 11.0, fontWeight: FontWeight.w500, color: textCol),
      ),
    );
  }

  Widget _buildSwitch(bool value, bool isDark, ValueChanged<bool> onChanged) {
    return SizedBox(
      height: 24.0,
      child: Switch(
        value: value,
        onChanged: onChanged,
        activeThumbColor: isDark ? Colors.white : const Color(0xFF0F172A),
        activeTrackColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        inactiveThumbColor: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
        inactiveTrackColor: isDark ? const Color(0xFF1E2433) : const Color(0xFFF1F5F9),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
