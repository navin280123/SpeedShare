import 'package:flutter/material.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';
import 'package:speedsharemob/widgets/speedshare_components.dart';

class SpeedShareAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final List<Widget>? actions;
  final bool showBackButton;
  final VoidCallback? onBackPressed;

  const SpeedShareAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.actions,
    this.showBackButton = false,
    this.onBackPressed,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 10);

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    return AppBar(
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: c.bg,
      centerTitle: false,
      automaticallyImplyLeading: false,
      leading: showBackButton
          ? Padding(
              padding: const EdgeInsets.only(left: 8),
              child: SsIconButton(
                icon: Icons.arrow_back_rounded,
                backgroundColor: c.surface2,
                color: c.ink,
                onPressed: onBackPressed ?? () => Navigator.maybePop(context),
              ),
            )
          : null,
      title: Row(
        children: [
          if (icon != null) ...[
            SsIconBox(
              icon: icon!,
              size: 38,
              iconSize: 20,
              backgroundColor: c.accentSoft,
              iconColor: c.accent,
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.5,
                    color: c.ink,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w400,
                      color: c.muted,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      actions: actions,
    );
  }
}
