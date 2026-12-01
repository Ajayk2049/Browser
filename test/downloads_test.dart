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

    testWidgets('uses the YouTube logo for YouTube videos and the video icon for other videos', (tester) async {
      const youTubeTask = DownloadTask(
        id: 'yt-video',
        url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
        destinationPath: '/storage/emulated/0/Download/Never Gonna Give You Up.mp4',
        totalBytes: 80 * 1024 * 1024,
        downloadedBytes: 80 * 1024 * 1024,
        progress: 1.0,
        status: DownloadStatus.completed,
      );
      await tester.pumpWidget(buildTestable(DownloadTaskCard(task: youTubeTask, onDelete: () {})));
      await tester.pumpAndSettle();
      expect(find.byIcon(PhosphorIcons.youtubeLogo), findsOneWidget);

      const genericVideoTask = DownloadTask(
        id: 'generic-video',
        url: 'https://cdn.example.com/movies/example-movie.mp4',
        destinationPath: '/storage/emulated/0/Download/example-movie.mp4',
        totalBytes: 80 * 1024 * 1024,
        downloadedBytes: 80 * 1024 * 1024,
        progress: 1.0,
        status: DownloadStatus.completed,
      );
      await tester.pumpWidget(buildTestable(DownloadTaskCard(task: genericVideoTask, onDelete: () {})));
      await tester.pumpAndSettle();
      expect(find.byIcon(PhosphorIcons.video), findsOneWidget);
    });

    testWidgets('uses fileZip for zip files and fileArchive for rar files', (tester) async {
      const zipTask = DownloadTask(
        id: 'zip-file',
        url: 'https://example.com/downloads/archive.zip',
        destinationPath: '/storage/emulated/0/Download/archive.zip',
        totalBytes: 10 * 1024 * 1024,
        downloadedBytes: 10 * 1024 * 1024,
        progress: 1.0,
        status: DownloadStatus.completed,
      );
      await tester.pumpWidget(buildTestable(DownloadTaskCard(task: zipTask, onDelete: () {})));
      await tester.pumpAndSettle();
      expect(find.byIcon(PhosphorIcons.fileZip), findsOneWidget);

      const rarTask = DownloadTask(
        id: 'rar-file',
        url: 'https://example.com/downloads/archive.rar',
        destinationPath: '/storage/emulated/0/Download/archive.rar',
        totalBytes: 10 * 1024 * 1024,
        downloadedBytes: 10 * 1024 * 1024,
        progress: 1.0,
        status: DownloadStatus.completed,
      );
      await tester.pumpWidget(buildTestable(DownloadTaskCard(task: rarTask, onDelete: () {})));
      await tester.pumpAndSettle();
      expect(find.byIcon(PhosphorIcons.fileArchive), findsOneWidget);
    });

    testWidgets('uses filePdf for PDFs and image for images', (tester) async {
      const pdfTask = DownloadTask(
        id: 'pdf-file',
        url: 'https://example.com/downloads/manual.pdf',
        destinationPath: '/storage/emulated/0/Download/manual.pdf',
        totalBytes: 10 * 1024 * 1024,
        downloadedBytes: 10 * 1024 * 1024,
        progress: 1.0,
        status: DownloadStatus.completed,
      );
      await tester.pumpWidget(buildTestable(DownloadTaskCard(task: pdfTask, onDelete: () {})));
      await tester.pumpAndSettle();
      expect(find.byIcon(PhosphorIcons.filePdf), findsOneWidget);

      const imageTask = DownloadTask(
        id: 'image-file',
        url: 'https://example.com/downloads/wallpaper.jpg',
        destinationPath: '/storage/emulated/0/Download/wallpaper.jpg',
        totalBytes: 10 * 1024 * 1024,
        downloadedBytes: 10 * 1024 * 1024,
        progress: 1.0,
        status: DownloadStatus.completed,
      );
      await tester.pumpWidget(buildTestable(DownloadTaskCard(task: imageTask, onDelete: () {})));
      await tester.pumpAndSettle();
      expect(find.byIcon(PhosphorIcons.image), findsOneWidget);
    });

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

      final urlField = find.byKey(const Key('download_source_url'));
      await tester.enterText(urlField, 'https://example.com/downloads/my_dataset.tar.gz');
      await tester.pumpAndSettle();

      final nameField = tester.widget<TextField>(find.byKey(const Key('download_file_name')));
      expect(nameField.controller!.text, 'my_dataset.tar.gz');
      expect(tester.widget<Text>(find.byKey(const Key('download_extension'))).data, 'gz');
      expect(find.byKey(const Key('download_start_button')), findsOneWidget);
      expect(find.byKey(const Key('download_queue_button')), findsOneWidget);
      expect(find.byKey(const Key('download_cancel_button')), findsOneWidget);
      expect(find.text('DOWNLOAD MANAGER'), findsOneWidget);
      expect(find.text('READY'), findsNothing);
      expect(find.byIcon(PhosphorIcons.disc), findsOneWidget);
    });

    testWidgets('uses the YouTube logo for YouTube videos and the video icon for other videos', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AddDownloadDialog(
              key: Key('youtube-dialog'),
              initialUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
              suggestedFileName: 'Never Gonna Give You Up.mp4',
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byIcon(PhosphorIcons.youtubeLogo), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AddDownloadDialog(
              key: Key('generic-video-dialog'),
              initialUrl: 'https://cdn.example.com/movies/example-movie.mp4',
              suggestedFileName: 'example-movie.mp4',
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byIcon(PhosphorIcons.video), findsOneWidget);
    });

    testWidgets('uses fileZip for zip files and fileArchive for rar files', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AddDownloadDialog(
              key: Key('zip-dialog'),
              initialUrl: 'https://example.com/downloads/archive.zip',
              suggestedFileName: 'archive.zip',
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byIcon(PhosphorIcons.fileZip), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AddDownloadDialog(
              key: Key('rar-dialog'),
              initialUrl: 'https://example.com/downloads/archive.rar',
              suggestedFileName: 'archive.rar',
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byIcon(PhosphorIcons.fileArchive), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AddDownloadDialog(
              key: Key('pdf-dialog'),
              initialUrl: 'https://example.com/downloads/manual.pdf',
              suggestedFileName: 'manual.pdf',
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byIcon(PhosphorIcons.filePdf), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AddDownloadDialog(
              key: Key('image-dialog'),
              initialUrl: 'https://example.com/downloads/wallpaper.jpg',
              suggestedFileName: 'wallpaper.jpg',
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byIcon(PhosphorIcons.image), findsOneWidget);
    });
  });

  group('DownloadStartedToast', () {
    for (final brightness in [Brightness.dark, Brightness.light]) {
      testWidgets('clamps filename to two lines and uses inverse ${brightness.name} theme', (tester) async {
        late BuildContext ctx;
        var viewed = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(useMaterial3: true, brightness: brightness),
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  ctx = context;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );

        DownloadStartedToast.show(
          messenger: ScaffoldMessenger.of(ctx),
          isDark: brightness == Brightness.dark,
          fileName:
              'A very long movie filename that must never grow beyond two lines in the download toast 2160p.mkv',
          onView: () => viewed = true,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final snack = tester.widget<SnackBar>(find.byType(SnackBar));
        final expectedBg = brightness == Brightness.dark ? Colors.white : const Color(0xFF0F172A);
        expect(snack.backgroundColor, expectedBg);

        final name = tester.widget<Text>(find.byKey(const Key('download_toast_file_name')));
        expect(name.maxLines, 2);
        expect(name.overflow, TextOverflow.ellipsis);
        expect(find.text('View'), findsOneWidget);

        final button = tester.widget<FilledButton>(find.byKey(const Key('download_toast_view')));
        final buttonBg = button.style?.backgroundColor?.resolve({});
        final expectedButtonBg = brightness == Brightness.dark ? const Color(0xFF0F172A) : Colors.white;
        expect(buttonBg, expectedButtonBg);

        await tester.tap(find.byKey(const Key('download_toast_view')));
        await tester.pump();
        expect(viewed, isTrue);
        await tester.pumpAndSettle();
      });
    }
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

    testWidgets('DownloadsScreen 3-dots opens parallel parts sheet and saves the choice', (tester) async {
      const channel = MethodChannel('com.dab/downloader');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getAllDownloads' || call.method == 'getStorageInfo') return null;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      await DownloadPreferencesService.instance.setParts(4);

      await tester.pumpWidget(const MaterialApp(home: DownloadsScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(PhosphorIcons.dotsThreeVertical));
      await tester.pumpAndSettle();
      expect(find.text('Download parts (4)'), findsOneWidget);
      await tester.tap(find.text('Download parts (4)'));
      await tester.pumpAndSettle();

      expect(find.text('Download parts'), findsOneWidget);
      expect(find.byKey(const Key('download_parts_10')), findsOneWidget);
      expect(find.byKey(const Key('download_parts_16')), findsOneWidget);
      await tester.tap(find.byKey(const Key('download_parts_6')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('download_parts_apply')));
      await tester.pumpAndSettle();
      expect(DownloadPreferencesService.instance.parts, 6);

      await DownloadPreferencesService.instance.setParts(4);
    });

    testWidgets('DownloadsScreen 3-dots opens concurrent downloads sheet and saves the choice', (tester) async {
      const channel = MethodChannel('com.dab/downloader');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getAllDownloads' || call.method == 'getStorageInfo') return null;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      await DownloadPreferencesService.instance.setMaxConcurrent(3);

      await tester.pumpWidget(const MaterialApp(home: DownloadsScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(PhosphorIcons.dotsThreeVertical));
      await tester.pumpAndSettle();
      expect(find.text('Concurrent downloads (3)'), findsOneWidget);
      await tester.tap(find.text('Concurrent downloads (3)'));
      await tester.pumpAndSettle();

      expect(find.text('Concurrent downloads'), findsOneWidget);
      await tester.tap(find.byKey(const Key('download_parts_6')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('download_concurrency_apply')));
      await tester.pumpAndSettle();
      expect(DownloadPreferencesService.instance.maxConcurrent, 6);

      await DownloadPreferencesService.instance.setMaxConcurrent(3);
    });

    testWidgets('Concurrent downloads slider can be dragged to Unlimited', (tester) async {
      const channel = MethodChannel('com.dab/downloader');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getAllDownloads' || call.method == 'getStorageInfo') return null;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      await DownloadPreferencesService.instance.setMaxConcurrent(3);

      await tester.pumpWidget(const MaterialApp(home: DownloadsScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(PhosphorIcons.dotsThreeVertical));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Concurrent downloads (3)'));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(Slider), const Offset(1000, 0));
      await tester.pumpAndSettle();
      expect(find.text('Unlimited'), findsWidgets);
      await tester.tap(find.byKey(const Key('download_concurrency_apply')));
      await tester.pumpAndSettle();
      expect(DownloadPreferencesService.instance.maxConcurrent, DownloadPreferencesService.unlimitedConcurrent);

      await DownloadPreferencesService.instance.setMaxConcurrent(3);
    });

    testWidgets('DirectDownloadDetailsScreen reflects server resume capability', (tester) async {
      const task = DownloadTask(
        id: 'no-resume',
        url: 'https://example.com/video.mp4',
        destinationPath: '/storage/emulated/0/Download/video.mp4',
        totalBytes: 20 * 1024 * 1024,
        downloadedBytes: 20 * 1024 * 1024,
        progress: 1.0,
        status: DownloadStatus.completed,
        supportsRanges: false,
      );

      await tester.pumpWidget(const MaterialApp(home: DirectDownloadDetailsScreen(initialTask: task)));
      await tester.pumpAndSettle();

      expect(find.text('Resume support'), findsOneWidget);
      expect(find.text('No'), findsOneWidget);
    });

    test('DownloadTask parses supportsRanges from the native map', () {
      final task = DownloadTask.fromMap({
        'id': 'range-capability',
        'url': 'https://example.com/file.zip',
        'destinationPath': 'file.zip',
        'supportsRanges': false,
      });
      expect(task.supportsRanges, isFalse);
      expect(task.toMap()['supportsRanges'], isFalse);
    });
  });
}

