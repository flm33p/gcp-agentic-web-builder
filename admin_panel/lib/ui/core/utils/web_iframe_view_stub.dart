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
        color: AdminColors.of(context).background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.of(context).border),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(
            Icons.auto_awesome_outlined,
            size: 24,
            color: AdminColors.of(context).primarySoft,
          ),
          const SizedBox(height: 8),
          Text(
            fallbackTitle,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
              color: AdminColors.of(context).textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            fallbackSubtitle,
            style: TextStyle(
              fontSize: 12,
              color: AdminColors.of(context).textMuted,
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
