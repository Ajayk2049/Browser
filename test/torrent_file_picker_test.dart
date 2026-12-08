import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:browser/features/downloads/models/torrent_inspection.dart';
import 'package:browser/features/downloads/utils/download_category_helper.dart';
import 'package:browser/features/downloads/widgets/download_detail_components.dart';
import 'package:browser/features/downloads/widgets/download_share_modal.dart';
import 'package:browser/features/downloads/widgets/download_start_dossier.dart';
import 'package:browser/features/downloads/widgets/torrent_file_picker_modal.dart';

void main() {
  const sampleFiles = [
    TorrentFileEntry(
      index: 0,
      name: 'ubuntu-24.04-desktop-amd64.iso',
      path: 'Ubuntu 24.04/ubuntu-24.04-desktop-amd64.iso',
      sizeBytes: 1536 * 1024 * 1024,
    ),
    TorrentFileEntry(
      index: 1,
      name: 'SHA256SUMS',
      path: 'Ubuntu 24.04/SHA256SUMS',
      sizeBytes: 128 * 1024,
    ),
    TorrentFileEntry(
      index: 2,
      name: 'readme.txt',
      path: 'Ubuntu 24.04/readme.txt',
      sizeBytes: 512 * 1024 * 1024,
    ),
  ];

  group('TorrentFilePickerModal & TorrentFilesSummaryCard', () {
    testWidgets('defaults all files selected, updates size/count on uncheck, and returns selected indices', (tester) async {
      List<int>? picked;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              final palette = DossierPalette.of(context);
              return Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: TorrentFilesSummaryCard(
                    palette: palette,
                    isLoading: false,
                    files: sampleFiles,
                    selectedIndices: const {0, 1, 2},
                    onTap: () async {
                      picked = await TorrentFilePickerModal.show(
                        context,
                        files: sampleFiles,
                        initialSelected: const {0, 1, 2},
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      );

      expect(find.text('All 3 files selected'), findsOneWidget);
      expect(find.textContaining('2.00 GB'), findsOneWidget);

      await tester.tap(find.byKey(const Key('torrent_files_picker_trigger')));
      await tester.pumpAndSettle();

      expect(find.text('Select files'), findsOneWidget);
      expect(find.text('3 of 3 selected • 2.00 GB'), findsOneWidget);
      expect(find.text('ubuntu-24.04-desktop-amd64.iso'), findsOneWidget);
      expect(find.text('1.50 GB'), findsOneWidget);
      expect(find.text('128.0 KB'), findsOneWidget);
      expect(find.text('512.0 MB'), findsOneWidget);

      // Uncheck the 512 MB file (readme.txt).
      await tester.tap(find.text('readme.txt'));
      await tester.pumpAndSettle();

      expect(find.textContaining('2 of 3 selected'), findsOneWidget);

      await tester.tap(find.byKey(const Key('torrent_files_apply_button')));
      await tester.pumpAndSettle();

      expect(picked, [0, 1]);
    });
  });

  group('DownloadCategoryHelper', () {
    test('routes extensions & URLs into Videos, Audio, Documents, Images, Torrents, Others', () {
      expect(DownloadCategoryHelper.resolveCategory(extension: 'mp4'), 'Videos');
      expect(DownloadCategoryHelper.resolveCategory(extension: 'bin', mediaType: 'video'), 'Videos');
      expect(DownloadCategoryHelper.resolveCategory(extension: 'mp3'), 'Audio');
      expect(DownloadCategoryHelper.resolveCategory(extension: 'bin', mediaType: 'audio'), 'Audio');
      expect(DownloadCategoryHelper.resolveCategory(extension: 'pdf'), 'Documents');
      expect(DownloadCategoryHelper.resolveCategory(extension: 'png'), 'Images');
      expect(DownloadCategoryHelper.resolveCategory(extension: 'bin', url: 'magnet:?xt=urn:btih:abc'), 'Torrents');
      expect(DownloadCategoryHelper.resolveCategory(extension: 'torrent'), 'Torrents');
      expect(DownloadCategoryHelper.resolveCategory(extension: 'apk'), 'Others');
    });
  });

  group('TorrentShareFilesModal', () {
    testWidgets('stages selected folder files before sharing', (tester) async {
      List<String>? staged;
      const diskFiles = [
        DownloadedDiskFile(
          path: '/storage/emulated/0/Download/Dab Browser/Torrents/Show/ep1.mkv',
          name: 'ep1.mkv',
          relativePath: 'ep1.mkv',
          sizeBytes: 700 * 1024 * 1024,
        ),
        DownloadedDiskFile(
          path: '/storage/emulated/0/Download/Dab Browser/Torrents/Show/ep2.mkv',
          name: 'ep2.mkv',
          relativePath: 'ep2.mkv',
          sizeBytes: 800 * 1024 * 1024,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  staged = await TorrentShareFilesModal.show(context, files: diskFiles);
                },
                child: const Text('Stage Share'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Stage Share'));
      await tester.pumpAndSettle();

      expect(find.text('Share files from folder'), findsOneWidget);
      expect(find.text('2 of 2 staged • 1.46 GB'), findsOneWidget);

      await tester.tap(find.text('ep2.mkv'));
      await tester.pumpAndSettle();

      expect(find.textContaining('1 of 2 staged'), findsOneWidget);

      await tester.tap(find.byKey(const Key('share_staged_files_button')));
      await tester.pumpAndSettle();

      expect(staged, ['/storage/emulated/0/Download/Dab Browser/Torrents/Show/ep1.mkv']);
    });
  });

  group('DownloadDetailComponents Share button state', () {
    testWidgets('disables Share while incomplete and enables once completed', (tester) async {
      var shareTaps = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              bottomSheet: DownloadDetailComponents.buildBottomActionBar(
                context: context,
                scaffoldBg: Colors.white,
                borderColor: Colors.grey,
                fgColor: Colors.black,
                isDark: false,
                isDownloading: true,
                isCompleted: false,
                onTogglePlayPause: () {},
                onShare: () => shareTaps++,
                onDelete: () {},
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Share'));
      expect(shareTaps, 0);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              bottomSheet: DownloadDetailComponents.buildBottomActionBar(
                context: context,
                scaffoldBg: Colors.white,
                borderColor: Colors.grey,
                fgColor: Colors.black,
                isDark: false,
                isDownloading: false,
                isCompleted: true,
                onTogglePlayPause: () {},
                onShare: () => shareTaps++,
                onDelete: () {},
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Share'));
      expect(shareTaps, 1);
    });
  });
}
