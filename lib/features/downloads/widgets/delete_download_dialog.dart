import 'dart:io';
import 'package:flutter/material.dart';
import '../models/download_task.dart';
import '../services/download_service.dart';

/// Modal dialog confirming single or multi-task download deletion with optional file purge.
/// Complies with rules.md §13, §25.1, §25.2, §25.7, and §29.2 (< 250 lines).
class DeleteDownloadDialog extends StatefulWidget {
  final List<DownloadTask> tasks;
  final DownloadService service;
  final VoidCallback? onDeleted;

  const DeleteDownloadDialog({
    super.key,
    required this.tasks,
    required this.service,
    this.onDeleted,
  });

  static Future<bool?> show(
    BuildContext context, {
    required DownloadTask task,
    required DownloadService service,
    VoidCallback? onDeleted,
  }) =>
      showMultiple(context, tasks: [task], service: service, onDeleted: onDeleted);

  static Future<bool?> showMultiple(
    BuildContext context, {
    required List<DownloadTask> tasks,
    required DownloadService service,
    VoidCallback? onDeleted,
  }) {
    if (tasks.isEmpty) return Future<bool?>.value(false);
    return showDialog<bool>(
      context: context,
      builder: (_) => DeleteDownloadDialog(
        tasks: tasks,
        service: service,
        onDeleted: onDeleted,
      ),
    );
  }

  @override
  State<DeleteDownloadDialog> createState() => _DeleteDownloadDialogState();
}

class _DeleteDownloadDialogState extends State<DeleteDownloadDialog> {
  bool _deleteFromStorage = false;

  String _fileName(DownloadTask task) {
    final raw = task.destinationPath.isNotEmpty ? task.destinationPath : task.url;
    return raw.split(Platform.pathSeparator).last.split('/').last;
  }

  Future<void> _handleConfirm() async {
    final willPurge = _deleteFromStorage;
    final count = widget.tasks.length;

    for (final task in widget.tasks) {
      final path = task.destinationPath;
      await widget.service.deleteDownload(task.id, deleteFile: willPurge);
      if (willPurge && path.isNotEmpty) {
        try {
          final f = File(path);
          if (f.existsSync()) f.deleteSync();
          for (final suffix in const ['.part', '.audio.part']) {
            final part = File('$path$suffix');
            if (part.existsSync()) part.deleteSync();
          }
        } catch (_) {}
      }
    }

    if (!mounted) return;
    widget.onDeleted?.call();
    Navigator.of(context).pop(true);

    final msg = count == 1
        ? (willPurge ? 'Download and file deleted' : 'Download removed from list')
        : (willPurge ? '$count downloads and files deleted' : '$count downloads removed from list');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.tasks.length;
    final title = count == 1 ? 'Delete download?' : 'Delete $count downloads?';
    final prompt = count == 1
        ? 'Are you sure you want to remove "${_fileName(widget.tasks.first)}" from downloads?'
        : 'Are you sure you want to remove $count selected downloads from the list?';
    final storageLabel = count == 1 ? 'Also delete file from storage' : 'Also delete files from storage';

    return AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(prompt),
          const SizedBox(height: 16),
          InkWell(
            onTap: () => setState(() => _deleteFromStorage = !_deleteFromStorage),
            child: Row(
              children: [
                Checkbox(
                  value: _deleteFromStorage,
                  onChanged: (val) => setState(() => _deleteFromStorage = val ?? false),
                ),
                Expanded(child: Text(storageLabel, style: const TextStyle(fontSize: 14))),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _handleConfirm,
          child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
        ),
      ],
    );
  }
}
