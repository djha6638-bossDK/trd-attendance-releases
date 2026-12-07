import 'package:flutter/material.dart';

import '../app/theme.dart';

/// One menu row in a home drawer: tinted icon box, title, optional summary
/// subtitle (live setting values) and a chevron.
class DrawerTile extends StatelessWidget {
  const DrawerTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: AppTheme.restBackground,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.line),
        ),
        child: Icon(icon, color: AppTheme.navy, size: 21),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppTheme.ink,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
            ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: AppTheme.muted,
        size: 22,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      onTap: onTap,
    );
  }
}
