import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../browser/models/search_engine.dart';
import '../services/search_engine_settings_service.dart';
import '../widgets/settings_app_bar.dart';
import '../widgets/settings_group_card.dart';

/// Dedicated screen to reorder or remove search engines.
/// Complies with rules.md §13, §29.2 (< 300 lines).
class ManageSearchEnginesScreen extends StatelessWidget {
  const ManageSearchEnginesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF0C0E14) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF131722) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    const headerColor = Color(0xFF64748B);

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: SettingsAppBar(
        title: 'Manage Search Engines',
        showSearch: false,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: ListenableBuilder(
        listenable: SearchEngineSettingsService.instance,
        builder: (context, _) {
          final s = SearchEngineSettingsService.instance.settings;
          final active = s.orderedActiveEngines;
          final canDeleteBuiltIn = active.length > 1;
          final hasCustomOrder = !_listEquals(active, SearchEngineSettingsModel.defaultBuiltInOrder);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 32.0),
            children: [
              _buildSectionHeader('SEARCH ENGINE ORDER (${active.length})', headerColor),
              Padding(
                padding: const EdgeInsets.only(left: 4.0, bottom: 12.0),
                child: Text(
                  'Drag to rearrange order. At least one search engine must remain active.',
                  style: TextStyle(fontFamily: 'Inter', fontSize: 12.0, color: textSecondary),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16.0),
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                clipBehavior: Clip.antiAlias,
                child: ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: active.length,
                  onReorderItem: (oldIndex, newIndex) =>
                      SearchEngineSettingsService.instance.reorderEngines(oldIndex, newIndex),
                  itemBuilder: (context, index) {
                    final engine = active[index];
                    final isDefault = s.defaultEngine == engine;
                    return _buildEngineRow(
                      key: ValueKey('manage_${engine.name}'),
                      index: index,
                      engine: engine,
                      isDefault: isDefault,
                      canDelete: canDeleteBuiltIn,
                      showDivider: index < active.length - 1,
                      isDark: isDark,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      borderColor: borderColor,
                    );
                  },
                ),
              ),
              if (s.customEngineName.isNotEmpty) ...[
                const SizedBox(height: 20.0),
                _buildSectionHeader('CUSTOM ENGINE', headerColor),
                SettingsGroupCard(
                  items: [
                    SettingsRowItem(
                      customLeading: _buildGlyphBox('+', isDark),
                      title: s.customEngineName,
                      subtitle: s.customEngineUrl,
                      trailing: IconButton(
                        tooltip: 'Delete custom engine',
                        icon: Icon(PhosphorIcons.trash, size: 18.0, color: textSecondary),
                        onPressed: () => SearchEngineSettingsService.instance.updateSettings(
                          (cur) => cur.copyWith(
                            customEngineName: '',
                            customEngineUrl: '',
                            defaultEngine: cur.defaultEngine == SearchEngine.custom
                                ? active.first
                                : cur.defaultEngine,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (s.removedEngines.isNotEmpty || hasCustomOrder) ...[
                const SizedBox(height: 20.0),
                _buildSectionHeader('RESET', headerColor),
                SettingsGroupCard(
                  items: [
                    SettingsRowItem(
                      icon: PhosphorIcons.clockCounterClockwise,
                      title: 'Restore default engines',
                      subtitle: s.removedEngines.isNotEmpty
                          ? 'Restore ${s.removedEngines.length} removed engine(s) and default order'
                          : 'Reset display order to default',
                      onTap: () => SearchEngineSettingsService.instance.restoreDefaultEngines(),
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildEngineRow({
    required Key key,
    required int index,
    required SearchEngine engine,
    required bool isDefault,
    required bool canDelete,
    required bool showDivider,
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
    required Color borderColor,
  }) {
    return Column(
      key: key,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12.0),
                  child: Icon(
                    PhosphorIcons.listDashes,
                    size: 18.0,
                    color: textSecondary,
                  ),
                ),
              ),
              _buildGlyphBox(engine.badgeGlyph, isDark),
              const SizedBox(width: 12.0),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            engine.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 15.0,
                              fontWeight: FontWeight.w500,
                              color: textPrimary,
                            ),
                          ),
                        ),
                        if (isDefault) ...[
                          const SizedBox(width: 8.0),
                          Text(
                            'Default',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11.0,
                              fontWeight: FontWeight.w600,
                              color: textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2.0),
                    Text(
                      engine.domainSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12.0,
                        color: textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: canDelete ? 'Delete ${engine.displayName}' : 'At least one engine required',
                icon: Icon(
                  PhosphorIcons.trash,
                  size: 18.0,
                  color: canDelete ? textSecondary : textSecondary.withValues(alpha: 0.35),
                ),
                onPressed: canDelete
                    ? () => SearchEngineSettingsService.instance.removeEngine(engine)
                    : null,
              ),
            ],
          ),
        ),
        if (showDivider) Divider(height: 1.0, thickness: 1.0, color: borderColor),
      ],
    );
  }

  Widget _buildGlyphBox(String glyph, bool isDark) {
    return Container(
      width: 34.0,
      height: 34.0,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E2433) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10.0),
      ),
      alignment: Alignment.center,
      child: Text(
        glyph,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 14.0,
          fontWeight: FontWeight.w700,
          color: isDark ? Colors.white : const Color(0xFF0F172A),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, Color color) {
    return Padding(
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
  }

  bool _listEquals(List<SearchEngine> a, List<SearchEngine> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
