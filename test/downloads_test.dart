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

    test('getChunks orders active segments left-to-right so block 1 never stays blank while later threads fill', () {
      const task = DownloadTask(
        id: 'test-3',
        url: 'https://example.com/movie.mkv',
        destinationPath: 'movie.mkv',
        segmentsCount: 4,
        progress: 0.16,
        segmentProgresses: [0.0, 0.4, 0.25, 0.0],
        status: DownloadStatus.downloading,
      );

      final chunks = task.getChunks(4);
      expect(chunks, [0.4, 0.25, 0.0, 0.0]);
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

    testWidgets('renders queued card with In queue subtitle and sandclock action', (tester) async {
      const task = DownloadTask(
        id: 'task-queued',
        url: 'https://example.com/files/linux-distro.iso',
        destinationPath: 'linux-distro.iso',
        totalBytes: 50 * 1024 * 1024,
        status: DownloadStatus.queued,
      );

      await tester.pumpWidget(
        buildTestable(
          DownloadTaskCard(
            task: task,
            queuePosition: 1,
            onDelete: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('In queue (#1) • 50.0 MB'), findsOneWidget);
      expect(find.byIcon(PhosphorIcons.hourglass), findsOneWidget);
      expect(find.byIcon(PhosphorIcons.play), findsNothing);
      expect(find.byIcon(PhosphorIcons.pause), findsNothing);
    });

    testWidgets('renders paused card with play action and no status badge', (tester) async {
      const task = DownloadTask(
        id: 'task-paused',
        url: 'https://example.com/files/archive.zip',
        destinationPath: 'archive.zip',
        totalBytes: 20 * 1024 * 1024,
        status: DownloadStatus.paused,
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

      expect(find.text('Paused'), findsNothing);
      expect(find.byIcon(PhosphorIcons.play), findsOneWidget);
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
        expect(find.text('Download started'), findsOneWidget);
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

    testWidgets('displays queue status text for manual and auto-queued downloads', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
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
        isDark: false,
        fileName: 'manual_queue.zip',
        onView: () {},
        queued: true,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Added to queue'), findsOneWidget);
      expect(find.byIcon(PhosphorIcons.hourglass), findsOneWidget);

      DownloadStartedToast.show(
        messenger: ScaffoldMessenger.of(ctx),
        isDark: true,
        fileName: 'auto_queue.zip',
        onView: () {},
        queued: true,
        autoQueued: true,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('In queue • Waiting for open slot'), findsOneWidget);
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

    test('DownloadTask parses supportsRanges and createdAtMs from the native map', () {
      final task = DownloadTask.fromMap({
        'id': 'range-capability',
        'url': 'https://example.com/file.zip',
        'destinationPath': 'file.zip',
        'supportsRanges': false,
        'createdAtMs': 1733550000000,
      });
      expect(task.supportsRanges, isFalse);
      expect(task.createdAtMs, 1733550000000);
      expect(task.toMap()['supportsRanges'], isFalse);
      expect(task.toMap()['createdAtMs'], 1733550000000);
    });

    test('buildGroupedDownloadEntries groups by date and sorts within each date', () {
      final now = DateTime(2026, 12, 7, 12, 0);
      final todayEarly = DateTime(2026, 12, 7, 9, 0).millisecondsSinceEpoch;
      final todayLate = DateTime(2026, 12, 7, 11, 30).millisecondsSinceEpoch;
      final yesterdayEarly = DateTime(2026, 12, 6, 8, 0).millisecondsSinceEpoch;
      final yesterdayLate = DateTime(2026, 12, 6, 19, 0).millisecondsSinceEpoch;
      final older = DateTime(2026, 12, 3, 14, 0).millisecondsSinceEpoch;

      final tasks = [
        DownloadTask(
          id: 't1',
          url: 'https://example.com/zebra.zip',
          destinationPath: '/dl/zebra.zip',
          totalBytes: 500,
          createdAtMs: todayEarly,
        ),
        DownloadTask(
          id: 't2',
          url: 'https://example.com/alpha.zip',
          destinationPath: '/dl/alpha.zip',
          totalBytes: 100,
          createdAtMs: todayLate,
        ),
        DownloadTask(
          id: 'y1',
          url: 'https://example.com/beta.iso',
          destinationPath: '/dl/beta.iso',
          totalBytes: 200,
          createdAtMs: yesterdayEarly,
        ),
        DownloadTask(
          id: 'y2',
          url: 'https://example.com/aardvark.iso',
          destinationPath: '/dl/aardvark.iso',
          totalBytes: 900,
          createdAtMs: yesterdayLate,
        ),
        DownloadTask(
          id: 'o1',
          url: 'https://example.com/old.pdf',
          destinationPath: '/dl/old.pdf',
          totalBytes: 300,
          createdAtMs: older,
        ),
      ];

      List<String> labels(List<DownloadListEntry> entries) => [
            for (final e in entries)
              if (e is DownloadDateHeader) 'H:${e.label}' else 'T:${(e as DownloadTaskEntry).task.id}',
          ];

      expect(
        labels(buildGroupedDownloadEntries(tasks, sortBy: DownloadSortBy.date, now: now)),
        ['H:TODAY', 'T:t2', 'T:t1', 'H:YESTERDAY', 'T:y2', 'T:y1', 'H:DEC 3, 2026', 'T:o1'],
      );
      expect(
        labels(buildGroupedDownloadEntries(tasks, sortBy: DownloadSortBy.name, now: now)),
        ['H:TODAY', 'T:t2', 'T:t1', 'H:YESTERDAY', 'T:y2', 'T:y1', 'H:DEC 3, 2026', 'T:o1'],
      );
      expect(
        labels(buildGroupedDownloadEntries(tasks, sortBy: DownloadSortBy.size, now: now)),
        ['H:TODAY', 'T:t1', 'T:t2', 'H:YESTERDAY', 'T:y2', 'T:y1', 'H:DEC 3, 2026', 'T:o1'],
      );
    });

    testWidgets('DownloadsScreen groups by date and sorts within each date via 3-dots menu', (tester) async {
      final now = DateTime.now();
      final todayMorning = DateTime(now.year, now.month, now.day, 8, 0).millisecondsSinceEpoch;
      final todayNoon = DateTime(now.year, now.month, now.day, 12, 0).millisecondsSinceEpoch;
      final yesterday = DateTime(now.year, now.month, now.day).subtract(const Duration(hours: 4)).millisecondsSinceEpoch;

      const channel = MethodChannel('com.dab/downloader');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getTasks') {
          return [
            {
              'id': 'today-big',
              'url': 'https://example.com/z_big.zip',
              'destinationPath': '/dl/z_big.zip',
              'totalBytes': 5000,
              'downloadedBytes': 5000,
              'progress': 1.0,
              'status': 'completed',
              'createdAtMs': todayMorning,
            },
            {
              'id': 'today-small',
              'url': 'https://example.com/a_small.zip',
              'destinationPath': '/dl/a_small.zip',
              'totalBytes': 1000,
              'downloadedBytes': 1000,
              'progress': 1.0,
              'status': 'completed',
              'createdAtMs': todayNoon,
            },
            {
              'id': 'yesterday-file',
              'url': 'https://example.com/yesterday.iso',
              'destinationPath': '/dl/yesterday.iso',
              'totalBytes': 9000,
              'downloadedBytes': 9000,
              'progress': 1.0,
              'status': 'completed',
              'createdAtMs': yesterday,
            },
          ];
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      await DownloadPreferencesService.instance.setSortBy(DownloadSortBy.date);

      await tester.pumpWidget(const MaterialApp(home: DownloadsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('TODAY'), findsOneWidget);
      expect(find.text('YESTERDAY'), findsOneWidget);
      // By date (newest first): a_small (todayNoon) appears above z_big (todayMorning), both above yesterday.iso.
      expect(tester.getTopLeft(find.text('a_small.zip')).dy, lessThan(tester.getTopLeft(find.text('z_big.zip')).dy));
      expect(tester.getTopLeft(find.text('z_big.zip')).dy, lessThan(tester.getTopLeft(find.text('yesterday.iso')).dy));

      // Switch to Sort by size from 3-dots menu: z_big (5000) moves above a_small (1000), but yesterday.iso stays under YESTERDAY.
      await tester.tap(find.byIcon(PhosphorIcons.dotsThreeVertical));
      await tester.pumpAndSettle();
      expect(find.text('Sort by date'), findsOneWidget);
      expect(find.text('Sort by name'), findsOneWidget);
      expect(find.text('Sort by size'), findsOneWidget);
      await tester.tap(find.text('Sort by size'));
      await tester.pumpAndSettle();

      expect(DownloadPreferencesService.instance.sortBy, DownloadSortBy.size);
      expect(tester.getTopLeft(find.text('z_big.zip')).dy, lessThan(tester.getTopLeft(find.text('a_small.zip')).dy));
      expect(tester.getTopLeft(find.text('a_small.zip')).dy, lessThan(tester.getTopLeft(find.text('yesterday.iso')).dy));

      // Switch to Sort by name: a_small moves back above z_big within TODAY.
      await tester.tap(find.byIcon(PhosphorIcons.dotsThreeVertical));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sort by name'));
      await tester.pumpAndSettle();

      expect(DownloadPreferencesService.instance.sortBy, DownloadSortBy.name);
      expect(tester.getTopLeft(find.text('a_small.zip')).dy, lessThan(tester.getTopLeft(find.text('z_big.zip')).dy));
      expect(tester.getTopLeft(find.text('z_big.zip')).dy, lessThan(tester.getTopLeft(find.text('yesterday.iso')).dy));

      await DownloadPreferencesService.instance.setSortBy(DownloadSortBy.date);
    });

    testWidgets('DownloadsScreen supports long-press multi-select and bulk delete', (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final deletedIds = <String>[];
      const channel = MethodChannel('com.dab/downloader');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getTasks') {
          return [
            {
              'id': 'dl-1',
              'url': 'https://example.com/first.zip',
              'destinationPath': '/dl/first.zip',
              'totalBytes': 1024,
              'downloadedBytes': 1024,
              'progress': 1.0,
              'status': 'completed',
              'createdAtMs': now,
            },
            {
              'id': 'dl-2',
              'url': 'https://example.com/second.zip',
              'destinationPath': '/dl/second.zip',
              'totalBytes': 2048,
              'downloadedBytes': 2048,
              'progress': 1.0,
              'status': 'completed',
              'createdAtMs': now - 1000,
            },
          ];
        }
        if (call.method == 'deleteDownload') {
          final args = Map<dynamic, dynamic>.from(call.arguments as Map);
          deletedIds.add(args['taskId'] as String);
          return true;
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(const MaterialApp(home: DownloadsScreen()));
      await tester.pumpAndSettle();

      // Long-press enters selection mode (does not open single delete dialog).
      await tester.longPress(find.text('first.zip'));
      await tester.pumpAndSettle();
      expect(find.text('Delete download?'), findsNothing);
      expect(find.text('1 selected'), findsOneWidget);
      expect(find.byIcon(PhosphorIcons.dotsThreeVertical), findsNothing);
      expect(find.byIcon(PhosphorIcons.trash), findsOneWidget);

      // Tap selects a second item.
      await tester.tap(find.text('second.zip'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);

      // Bulk delete deletes both tasks and exits selection mode.
      await tester.tap(find.byIcon(PhosphorIcons.trash));
      await tester.pumpAndSettle();
      expect(find.text('Delete 2 downloads?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(deletedIds, unorderedEquals(['dl-1', 'dl-2']));
      expect(find.text('first.zip'), findsNothing);
      expect(find.text('second.zip'), findsNothing);
      expect(find.byIcon(PhosphorIcons.dotsThreeVertical), findsOneWidget);
    });

    testWidgets('DownloadsScreen displays queue banner and In queue #1 badge for queued tasks', (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      const channel = MethodChannel('com.dab/downloader');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getTasks') {
          return [
            {
              'id': 'dl-active',
              'url': 'https://example.com/active.iso',
              'destinationPath': '/dl/active.iso',
              'totalBytes': 100 * 1024 * 1024,
              'downloadedBytes': 25 * 1024 * 1024,
              'speedBytesPerSec': 2 * 1024 * 1024,
              'progress': 0.25,
              'status': 'downloading',
              'createdAtMs': now - 2000,
            },
            {
              'id': 'dl-queued',
              'url': 'https://example.com/waiting.zip',
              'destinationPath': '/dl/waiting.zip',
              'totalBytes': 50 * 1024 * 1024,
              'downloadedBytes': 0,
              'progress': 0.0,
              'status': 'queued',
              'createdAtMs': now,
            },
          ];
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(const MaterialApp(home: DownloadsScreen()));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('downloads_queue_banner')), findsOneWidget);
      expect(find.text('1 download in queue'), findsOneWidget);
      expect(find.text('In queue (#1) • 50.0 MB'), findsOneWidget);
      expect(find.byIcon(PhosphorIcons.hourglass), findsNWidgets(2));
    });
  });

  group('DuplicateDownloadHelper & DuplicateDownloadDialog', () {
    test('resolveUniquePath appends (1) and increments without doubling existing suffixes', () {
      final existingOnDisk = <String>{'/dl/movie.mp4', '/dl/movie (1).mp4'};
      expect(
        DuplicateDownloadHelper.resolveUniquePath(
          '/dl/archive.zip',
          existsCheck: (p) => p == '/dl/archive.zip',
        ),
        '/dl/archive (1).zip',
      );
      expect(
        DuplicateDownloadHelper.resolveUniquePath(
          '/dl/movie.mp4',
          existsCheck: existingOnDisk.contains,
        ),
        '/dl/movie (2).mp4',
      );
      expect(
        DuplicateDownloadHelper.resolveUniquePath(
          '/dl/movie (1).mp4',
          existsCheck: existingOnDisk.contains,
        ),
        '/dl/movie (2).mp4',
      );
      expect(
        DuplicateDownloadHelper.resolveUniquePath(
          '/dl/README',
          existsCheck: (p) => p == '/dl/README',
        ),
        '/dl/README (1)',
      );
      expect(
        DuplicateDownloadHelper.resolveUniquePath(
          '/dl/report.pdf',
          existingTasks: const [
            DownloadTask(
              id: 't1',
              url: 'https://example.com/report.pdf',
              destinationPath: '/dl/report (1).pdf',
              status: DownloadStatus.queued,
            ),
          ],
          existsCheck: (_) => false,
        ),
        '/dl/report (2).pdf',
      );
    });

    test('check detects duplicate links and generates numbered suggestion', () async {
      const existing = DownloadTask(
        id: 't1',
        url: 'https://example.com/files/archive.zip',
        destinationPath: '/dl/archive.zip',
        status: DownloadStatus.completed,
      );

      final match = await DuplicateDownloadHelper.check(
        destinationPath: '/dl/archive.zip',
        url: 'https://example.com/files/archive.zip',
        activeTasksOverride: const [existing],
        existsCheck: (_) => false,
      );
      expect(match, isNotNull);
      expect(match!.originalFileName, 'archive.zip');
      expect(match.numberedFileName, 'archive (1).zip');

      final none = await DuplicateDownloadHelper.check(
        destinationPath: '/dl/other.zip',
        url: 'https://example.com/files/other.zip',
        activeTasksOverride: const [existing],
        existsCheck: (_) => false,
      );
      expect(none, isNull);
    });

    testWidgets('DuplicateDownloadDialog returns keepBoth, replace, and cancel actions', (tester) async {
      const match = DuplicateDownloadMatch(
        originalPath: '/dl/archive.zip',
        originalFileName: 'archive.zip',
        numberedPath: '/dl/archive (1).zip',
        numberedFileName: 'archive (1).zip',
        matchingTasks: [],
        existsOnDisk: true,
      );
      DuplicateDownloadAction? picked;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  picked = await DuplicateDownloadDialog.show(context, match: match);
                },
                child: const Text('Prompt'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Prompt'));
      await tester.pumpAndSettle();
      expect(find.text('File already exists'), findsOneWidget);
      expect(find.text('Keep both (archive (1).zip)'), findsOneWidget);
      expect(find.text('Replace the file'), findsOneWidget);
      expect(find.text('Do nothing'), findsOneWidget);

      await tester.tap(find.byKey(const Key('duplicate_keep_both_button')));
      await tester.pumpAndSettle();
      expect(picked, DuplicateDownloadAction.keepBoth);

      await tester.tap(find.text('Prompt'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('duplicate_replace_button')));
      await tester.pumpAndSettle();
      expect(picked, DuplicateDownloadAction.replace);

      await tester.tap(find.text('Prompt'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('duplicate_cancel_button')));
      await tester.pumpAndSettle();
      expect(picked, DuplicateDownloadAction.cancel);
    });

    test('sanitizeDownloadFileName preserves extension over 120 chars and prefers real ext over bin', () {
      const longMkv =
          'www.1TamilMV.io - Vibe (2026) HQ HDRip - 1080p - HEVC - x265 - [Tamil + Telugu + Hindi] - (DD+5.1 - 192Kbps) - 1.5GB - ESub.mkv';
      final sanitized = sanitizeDownloadFileName(longMkv, 'bin');
      expect(sanitized.endsWith('.mkv'), isTrue);
      expect(sanitized.length <= 120, isTrue);

      final numbered = DuplicateDownloadHelper.resolveUniquePath(
        '/dl/$sanitized',
        existsCheck: (p) => p == '/dl/$sanitized',
      );
      expect(numbered.endsWith(' (1).mkv'), isTrue);
    });

    testWidgets('DownloadTaskCard resolves file icon with (1), #, and URL fallback for queued .bin names', (tester) async {
      const queuedWithHash = DownloadTask(
        id: 'q-hash',
        url: 'https://example.com/movie.mkv',
        destinationPath: '/dl/Movie #1 (1).mkv',
        totalBytes: 5000,
        status: DownloadStatus.queued,
      );
      const queuedBinFallback = DownloadTask(
        id: 'q-bin',
        url: 'https://nw18.seedr.cc/ff_get/1/2/Sample.Video.1080p.mkv?st=abc&e=123',
        destinationPath: '/dl/Sample.Video.1080p (1).bin',
        totalBytes: 5000,
        status: DownloadStatus.queued,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                DownloadTaskCard(task: queuedWithHash, onDelete: () {}, queuePosition: 1),
                DownloadTaskCard(task: queuedBinFallback, onDelete: () {}, queuePosition: 2),
              ],
            ),
          ),
        ),
      );

      expect(find.byIcon(PhosphorIcons.video), findsNWidgets(2));
      expect(find.byIcon(PhosphorIcons.file), findsNothing);
    });
  });
}

