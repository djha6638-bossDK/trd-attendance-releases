import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/theme.dart';
import '../core/app_constants.dart';
import 'app_logo.dart';

/// Shows the app-details dialog: logo, app name, version, developer credit
/// and email (with a copy button). Shared by the staff and admin homes.
Future<void> showAppInfoDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppLogo(size: 72),
          const SizedBox(height: 14),
          Text(
            AppConstants.appName,
            style: Theme.of(dialogContext).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            'Version ${AppConstants.appVersion}',
            style: Theme.of(
              dialogContext,
            ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
          ),
          const SizedBox(height: 3),
          Text(
            AppConstants.appTagline,
            style: Theme.of(
              dialogContext,
            ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const _InfoBlock(
            icon: Icons.person_outline_rounded,
            label: 'Made by',
            value: AppConstants.developerName,
          ),
          const _InfoBlock(
            icon: Icons.email_outlined,
            label: 'Email',
            value: AppConstants.developerEmail,
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: () => _copyDeveloperEmail(context),
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: const Text('Copy email address'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

Future<void> _copyDeveloperEmail(BuildContext context) async {
  await Clipboard.setData(
    const ClipboardData(text: AppConstants.developerEmail),
  );
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Email copied to clipboard.')));
  }
}

/// Label-above-value info row. The value gets the full width, so long
/// values such as an email address never break mid-word.
class _InfoBlock extends StatelessWidget {
  const _InfoBlock({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: AppTheme.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
