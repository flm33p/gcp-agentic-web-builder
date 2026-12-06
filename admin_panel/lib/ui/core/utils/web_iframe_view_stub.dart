import 'package:flutter/material.dart';

import '../theme/admin_theme.dart';

/// Non-web / VM test fallback for live interactive effect preview iframes.
class WebIframeView extends StatelessWidget {
  const WebIframeView({
    super.key,
    required this.url,
    required this.fallbackTitle,
    required this.fallbackSubtitle,
    this.height = 180,
  });

  final String url;
  final String fallbackTitle;
  final String fallbackSubtitle;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.border),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          const Icon(
            Icons.auto_awesome_outlined,
            size: 24,
            color: AdminColors.primarySoft,
          ),
          const SizedBox(height: 8),
          Text(
            fallbackTitle,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
              color: AdminColors.textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            fallbackSubtitle,
            style: const TextStyle(
              fontSize: 12,
              color: AdminColors.textMuted,
            ),
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
