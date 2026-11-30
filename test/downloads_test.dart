import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:browser/features/downloads/downloads.dart';

void main() {
  group('DownloadTask 1DM+ multithreaded chunks', () {
    test('getChunks calculates segment progress correctly across threads', () {
      // 50% overall progress across 8 segments
      const task = DownloadTask(
        id: 'test-1',
        url: 'https://example.com/file.zip',
        destinationPath: 'file.zip',
        segmentsCount: 8,
        totalBytes: 1000,
        downloadedBytes: 500,
        progress: 0.5,
        status: DownloadStatus.downloading,
      );

      final chunks = task.getChunks(8);
      expect(chunks.length, 8);
      // First 4 chunks are fully completed (1.0)
      expect(chunks[0], 1.0);
      expect(chunks[1], 1.0);
      expect(chunks[2], 1.0);
      expect(chunks[3], 1.0);
      // Chunks 5-8 are 0.0
      expect(chunks[4], 0.0);
      expect(chunks[5], 0.0);
      expect(chunks[6], 0.0);
      expect(chunks[7], 0.0);
    });

    test('getChunks handles partial progress on active segment', () {
      // 53.8% progress with 8 segments (span = 0.125)
      // Segment 4 starts at 0.50 and ends at 0.625
      const task = DownloadTask(
        id: 'test-2',
        url: 'https://example.com/file.iso',
        destinationPath: 'file.iso',
        segmentsCount: 8,
        progress: 0.538,
        status: DownloadStatus.downloading,
      );

      final chunks = task.getChunks(8);
      expect(chunks[0], 1.0);
      expect(chunks[1], 1.0);
      expect(chunks[2], 1.0);
      expect(chunks[3], 1.0);
      // Chunk index 4 has partial progress
      expect(chunks[4], greaterThan(0.0));
      expect(chunks[4], lessThan(1.0));
      // Chunk index 5 has 0.0
      expect(chunks[5], 0.0);
    });
  });

  group('DownloadTaskCard Widget', () {
    Widget buildTestable(Widget child) {
      return MaterialApp(
        theme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
        home: Scaffold(body: child),
      );
    }

    testWidgets('renders active downloading card with 1DM+ chunks and pause button', (tester) async {
      const task = DownloadTask(
        id: 'task-active',
        url: 'https://releases.ubuntu.com/24.04/ubuntu-24.04-live-server.iso',
        destinationPath: 'ubuntu-24.04-live-server.iso',
        segmentsCount: 6,
        totalBytes: 2791728742,
        downloadedBytes: 1503238553,
        speedBytesPerSec: 19084083,
        progress: 0.538,
        status: DownloadStatus.downloading,
      );

      await tester.pumpWidget(
        buildTestable(
          DownloadTaskCard(
            task: task,
            onDelete: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ubuntu-24.04-live-server.iso'), findsOneWidget);
      expect(find.textContaining('18.2 MB/s'), findsOneWidget);
      expect(find.byIcon(PhosphorIcons.pause), findsOneWidget);
    });

    testWidgets('renders completed card with checkmark and formatted date', (tester) async {
      const task = DownloadTask(
        id: 'task-done',
        url: 'https://cdn.example.com/audio/interstellar_main_theme.flac',
        destinationPath: 'interstellar_main_theme.flac',
        totalBytes: 44879052,
        downloadedBytes: 44879052,
        progress: 1.0,
        status: DownloadStatus.completed,
        dateLabel: 'Today, 3:14 PM',
      );

      await tester.pumpWidget(
        buildTestable(
          DownloadTaskCard(
            task: task,
            onDelete: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('interstellar_main_theme.flac'), findsOneWidget);
      expect(find.textContaining('42.8 MB • Today, 3:14 PM'), findsOneWidget);
      expect(find.byIcon(PhosphorIcons.check), findsOneWidget);
    });
  });

  group('DownloadSpeedDialFab Widget', () {
    testWidgets('renders B&W FAB and expands options without error', (tester) async {
      var addedLink = false;
      var fromClipboard = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
          home: Scaffold(
            floatingActionButton: DownloadSpeedDialFab(
              isOpen: true,
              onToggle: () {},
              onAddLink: () => addedLink = true,
              onFromClipboard: () => fromClipboard = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('From clipboard'), findsOneWidget);
      expect(find.text('Add link'), findsOneWidget);

      await tester.tap(find.text('Add link'));
      expect(addedLink, isTrue);

      await tester.tap(find.text('From clipboard'));
      expect(fromClipboard, isTrue);
    });
  });

  group('UrlMetadataHelper candidate extraction', () {
    test('extractCandidateName extracts filename from path or query', () {
      expect(
        UrlMetadataHelper.extractCandidateName('https://releases.ubuntu.com/24.04/ubuntu-24.04-live-server.iso'),
        'ubuntu-24.04-live-server.iso',
      );
      expect(
        UrlMetadataHelper.extractCandidateName('https://cdn.example.com/download?file=custom_archive.zip'),
        'custom_archive.zip',
      );
      expect(
        UrlMetadataHelper.extractExtension('ubuntu-24.04-live-server.iso'),
        'iso',
      );
      expect(
        UrlMetadataHelper.extractCandidateName('magnet:?xt=urn:btih:c12fe1c06bba254a9dc9f519b335de7ece74fed&dn=Big+Buck+Bunny'),
        'Big Buck Bunny',
      );
    });
  });

  group('AddDownloadDialog manual entry', () {
    testWidgets('entering url manually auto-populates candidate filename and extension', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AddDownloadDialog(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final urlField = find.byType(TextField).first;
      await tester.enterText(urlField, 'https://example.com/downloads/my_dataset.tar.gz');
      await tester.pumpAndSettle();

      // Ensure candidate name is immediately populated without requiring Enter
      expect(find.text('my_dataset.tar.gz'), findsOneWidget);
      expect(find.text('gz'), findsOneWidget);
    });
  });

  group('Elapsed time & SpeedLimitDialog UX', () {
    test('DownloadTask formats elapsedSeconds, avgSpeed, and upload fields', () {
      final task = DownloadTask.fromMap({
        'id': 'dl-1',
        'url': 'https://example.com/archive.zip',
        'destinationPath': '/tmp/archive.zip',
        'totalBytes': 10 * 1024 * 1024,
        'downloadedBytes': 10 * 1024 * 1024,
        'elapsedSeconds': 125,
        'uploadSpeedBytesPerSec': 512 * 1024,
        'uploadLimitBytesPerSec': 1024 * 1024,
        'status': 'completed',
      });
      expect(task.elapsedFormatted, '2m 5s');
      expect(task.uploadSpeedFormatted, '512.0 KB/s');
      expect(task.uploadLimitBytesPerSec, 1024 * 1024);
      expect(task.avgSpeedFormatted, '81.9 KB/s');
    });

    testWidgets('SpeedLimitDialog slider + preset chip sends method call on Apply', (tester) async {
      final calls = <MethodCall>[];
      const channel = MethodChannel('com.dab/downloader');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'setSpeedLimit') return true;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SpeedLimitDialog(taskId: 'tor-1', currentLimitBytes: 0, isUpload: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Upload speed limit'), findsOneWidget);
      expect(find.text('Applies to this torrent'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);

      await tester.tap(find.text('2.5 MB/s'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(calls.length, 1);
      expect(calls.first.method, 'setSpeedLimit');
      expect(calls.first.arguments['taskId'], 'tor-1');
      expect(calls.first.arguments['bytesPerSec'], 2621440);
      expect(calls.first.arguments['isUpload'], true);
    });

    testWidgets('DirectDownloadDetailsScreen shows elapsed time when completed and 3-dots speed limit menu', (tester) async {
      const task = DownloadTask(
        id: 'direct-done',
        url: 'https://example.com/video.mp4',
        destinationPath: '/storage/emulated/0/Download/video.mp4',
        segmentsCount: 8,
        totalBytes: 20 * 1024 * 1024,
        downloadedBytes: 20 * 1024 * 1024,
        elapsedSeconds: 125,
        progress: 1.0,
        status: DownloadStatus.completed,
      );

      await tester.pumpWidget(
        const MaterialApp(home: DirectDownloadDetailsScreen(initialTask: task)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Completed in 2m 5s'), findsOneWidget);
      expect(find.text('TIME TAKEN'), findsOneWidget);
      expect(find.text('AVG SPEED'), findsOneWidget);
      expect(find.text('Speed limit'), findsNothing);

      await tester.tap(find.byIcon(PhosphorIcons.dotsThreeVertical));
      await tester.pumpAndSettle();
      expect(find.text('Download speed limit'), findsOneWidget);
    });

    testWidgets('TorrentDetailsScreen shows elapsed time when completed and download + upload limit menu', (tester) async {
      const task = DownloadTask(
        id: 'tor-done',
        url: 'magnet:?xt=urn:btih:abcdef123456',
        destinationPath: '/storage/emulated/0/Download/linux.iso',
        isTorrent: true,
        totalBytes: 1024 * 1024 * 1024,
        downloadedBytes: 1024 * 1024 * 1024,
        uploadSpeedBytesPerSec: 256 * 1024,
        elapsedSeconds: 3665,
        seeders: 12,
        progress: 1.0,
        status: DownloadStatus.completed,
      );

      await tester.pumpWidget(
        const MaterialApp(home: TorrentDetailsScreen(initialTask: task)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Completed in 1h 1m'), findsOneWidget);
      expect(find.text('TIME TAKEN'), findsOneWidget);
      expect(find.text('UPLOAD'), findsOneWidget);
      expect(find.text('Speed limit'), findsNothing);

      await tester.tap(find.byIcon(PhosphorIcons.dotsThreeVertical));
      await tester.pumpAndSettle();
      expect(find.text('Download speed limit'), findsOneWidget);
      expect(find.text('Upload speed limit'), findsOneWidget);
    });

    testWidgets('DownloadsScreen 3-dots opens universal Download speed limit sheet', (tester) async {
      const channel = MethodChannel('com.dab/downloader');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getAllDownloads' || call.method == 'getStorageInfo') return null;
        if (call.method == 'getGlobalSpeedLimits') return {'downloadBytesPerSec': 5 * 1024 * 1024, 'uploadBytesPerSec': 0};
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(const MaterialApp(home: DownloadsScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(PhosphorIcons.dotsThreeVertical));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Download speed limit'));
      await tester.pumpAndSettle();

      expect(find.text('Universal limit for all downloads'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
    });
  });
}

