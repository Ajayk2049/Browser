import '../widgets/settings_group_card.dart';

/// Searchable index entry representing a top-level or sub-page setting.
class SettingsSearchEntry {
  final SettingsRowItem row;
  final String section;
  final List<String> keywords;

  const SettingsSearchEntry({
    required this.row,
    required this.section,
    this.keywords = const [],
  });

  bool matches(String rawQuery) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    final hay = [
      row.title,
      row.subtitle,
      section,
      ...keywords,
    ].join(' ').toLowerCase();
    return q.split(RegExp(r'\s+')).every(hay.contains);
  }
}
