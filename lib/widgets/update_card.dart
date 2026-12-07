import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/theme.dart';
import '../core/app_constants.dart';
import '../providers/update_providers.dart';
import '../services/update_service.dart';

/// Homepage card announcing a newer GitHub release.
///
/// Flow: Update now → download with progress (cancellable) → Android
/// installer opens. "Later" dismisses this version for good on this device.
class UpdateCard extends ConsumerStatefulWidget {
  const UpdateCard({required this.info, super.key});

  final UpdateReleaseInfo info;

  @override
  ConsumerState<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends ConsumerState<UpdateCard> {
  bool _dismissed = false;
  bool _downloading = false;
  bool _cancelRequested = false;
  bool _installStarted = false;
  double? _progress;
  String? _error;
  File? _downloadedFile;

  UpdateReleaseInfo get info => widget.info;

  Future<void> _dismiss() async {
    await ref.read(updateServiceProvider).dismiss(info.version);
    if (mounted) {
      setState(() => _dismissed = true);
    }
  }

  Future<void> _startDownload() async {
    setState(() {
      _downloading = true;
      _cancelRequested = false;
      _progress = null;
      _error = null;
      _installStarted = false;
    });

    final service = ref.read(updateServiceProvider);
    try {
      final file = await service.downloadApk(
        info,
        onProgress: (progress) {
          if (mounted) {
            setState(() => _progress = progress);
          }
        },
        isCancelled: () => _cancelRequested,
      );
      if (!mounted) {
        return;
      }
      if (file == null) {
        // Cancelled by the user.
        setState(() => _downloading = false);
        return;
      }
      _downloadedFile = file;
      setState(() => _downloading = false);
      await _install(file);
    } catch (error) {
      debugPrint('Update download failed: $error');
      if (mounted) {
        setState(() {
          _downloading = false;
          _error = 'Download failed. Check your internet and try again.';
        });
      }
    }
  }

  Future<void> _install(File file) async {
    final result = await ref.read(updateServiceProvider).installApk(file);
    if (!mounted) {
      return;
    }
    if (result == 'needs_permission') {
      setState(() {
        _error =
            'Please allow installs in system settings, then tap '
            'Install again.';
      });
    } else if (result.startsWith('error')) {
      setState(() {
        _error = 'Could not open the installer. Please try again.';
      });
    } else {
      setState(() {
        _installStarted = true;
        _error = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) {
      return const SizedBox.shrink();
    }

    final progressPercent = _progress == null
        ? null
        : (_progress! * 100).round();

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppTheme.navy,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.system_update_rounded,
                    color: Colors.white,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'New update available',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Version ${info.version} is ready. '
                        'You are on ${AppConstants.appVersion}.',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppTheme.danger,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            if (_installStarted) ...[
              const SizedBox(height: 12),
              Text(
                'Complete the installation from the system prompt, then '
                'reopen the app.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
              ),
            ],
            if (_downloading) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(value: _progress),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      progressPercent == null
                          ? 'Downloading update...'
                          : 'Downloading... $progressPercent%',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _cancelRequested = true),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _downloadedFile != null
                          ? () => _install(_downloadedFile!)
                          : _startDownload,
                      icon: Icon(
                        _downloadedFile != null
                            ? Icons.install_mobile_rounded
                            : Icons.download_rounded,
                        size: 18,
                      ),
                      label: Text(
                        _downloadedFile != null
                            ? 'Install update'
                            : 'Update now',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  TextButton(onPressed: _dismiss, child: const Text('Later')),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
