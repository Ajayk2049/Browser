import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../downloads/widgets/add_download_dialog.dart';
import '../models/browser_tab.dart';
import '../models/home_content_item.dart';
import '../services/bookmarks_service.dart';
import '../services/quick_links_service.dart';
import 'add_quick_link_dialog.dart';
import 'browser_tabs_sheet.dart';
import 'browser_toast.dart';
import 'media_grabber_sheet.dart';

export 'media_grabber_sheet.dart' show DetectedMedia;

/// Helper handling shortcuts management on home screen.
/// Adheres to rules.md §13, §29.2 (< 200 lines).
class BrowserShortcutHelper {
  static Future<void> openAddQuickLink(BuildContext context) async {
    final item = await AddQuickLinkDialog.show(context);
    if (item != null && context.mounted) {
      BrowserToast.show(context, message: 'Added "${item.title}" to shortcuts');
    }
  }

  static Future<void> confirmRemoveQuickLink(BuildContext context, QuickLink item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove shortcut?'),
        content: Text('Remove "${item.title}" from shortcuts?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) await QuickLinksService.instance.removeQuickLink(item.id);
  }

  static Future<void> openMediaGrabber(BuildContext context, List<DetectedMedia> items, {List<DetectedMedia> previews = const []}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MediaGrabberSheet(items: items, previews: previews),
    );
  }

  static Future<void> promptDownload(BuildContext context, String url) async {
    if (url.isNotEmpty && context.mounted) {
      await AddDownloadDialog.show(context, initialUrl: url);
    }
  }

  static Future<void> toggleBookmark(BuildContext context, BrowserTabSession tab) async {
    if (tab.isHome || tab.url.isEmpty) return;
    final title = tab.title.isNotEmpty ? tab.title : tab.url;
    final wasAdded = await BookmarksService.instance.toggleBookmark(url: tab.url, title: title);
    if (!context.mounted) return;
    BrowserToast.show(
      context,
      message: wasAdded ? 'Page added to bookmarks' : 'Bookmark removed',
    );
  }

  static void sharePage(String url, String title) {
    if (url.isNotEmpty) {
      const MethodChannel('com.dab/downloader').invokeMethod('shareUrl', {'url': url, 'title': title});
    }
  }

  static Future<void> openTabsSheet(
    BuildContext context, {
    required List<BrowserTabInfo> normalTabs,
    required List<BrowserTabInfo> privateTabs,
    List<RecentlyClosedTab> recentlyClosedTabs = const [],
    int initialSegment = 0,
    required void Function(String id, bool isPrivate) onSelect,
    required void Function(String id, bool isPrivate) onClose,
    required void Function(bool isPrivate) onNewTab,
    ValueChanged<RecentlyClosedTab>? onReopenClosed,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => BrowserTabsSheet(
          normalTabs: normalTabs,
          privateTabs: privateTabs,
          recentlyClosedTabs: recentlyClosedTabs,
          initialSegment: initialSegment,
          onSelect: (id, isPrivate) { onSelect(id, isPrivate); Navigator.of(sCtx).pop(); },
          onClose: (id, isPrivate) { onClose(id, isPrivate); setSheetState(() {}); },
          onNewTab: (isPrivate) { onNewTab(isPrivate); Navigator.of(sCtx).pop(); },
          onReopenClosed: onReopenClosed == null
              ? null
              : (tab) {
                  Navigator.of(sCtx).pop();
                  onReopenClosed(tab);
                },
        ),
      ),
    );
  }
}

