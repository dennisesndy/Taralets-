import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text.dart';

enum _Kind { orange, navy, ghost }

/// The three Figma buttons: OrangeBtn (gradient + glow), NavyBtn, GhostBtn.
class TaraletsButton extends StatelessWidget {
  const TaraletsButton.orange({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.full = true,
    this.small = false,
    this.isLoading = false,
  }) : _kind = _Kind.orange;

  const TaraletsButton.navy({
    super.key,
    required this.label,
    required this.onPressed,
    this.full = true,
    this.isLoading = false,
  }) : _kind = _Kind.navy,
       icon = null,
       small = false;

  const TaraletsButton.ghost({
    super.key,
    required this.label,
    required this.onPressed,
    this.full = true,
    this.isLoading = false,
  }) : _kind = _Kind.ghost,
       icon = null,
       small = false;

  final String label;
  final VoidCallback? onPressed;
  final Widget? icon;
  final bool full;
  final bool small;
  final bool isLoading;
  final _Kind _kind;

  @override
  Widget build(BuildContext context) {
    final isOrange = _kind == _Kind.orange;
    final isGhost = _kind == _Kind.ghost;

    final fg = isGhost ? AppColors.text : Colors.white;
    final fontSize = small ? 13.0 : 15.0;
    final weight = isGhost ? FontWeight.w600 : FontWeight.w700;

    final decoration = BoxDecoration(
      borderRadius: BorderRadius.circular(12),
      gradient: isOrange
          ? const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.orange, AppColors.orangeLight],
            )
          : null,
      color: isOrange ? null : (isGhost ? Colors.white : AppColors.navy),
      border: isGhost ? Border.all(color: AppColors.border, width: 1.5) : null,
      boxShadow: isOrange
          ? [
              BoxShadow(
                color: AppColors.orange.withValues(alpha: 0.3),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ]
          : null,
    );

    final padding = EdgeInsets.symmetric(
      horizontal: small ? 20 : 24,
      vertical: isGhost ? 14 : (small ? 11 : 15),
    );

    final button = _AsyncActionButton(
      externallyLoading: isLoading,
      onPressed: onPressed,
      builder: (loading) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        child: Container(
          decoration: decoration,
          padding: padding,
          alignment: Alignment.center,
          child: loading
              ? SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: fg),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[icon!, const SizedBox(width: 8)],
                    Flexible(
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.ui(fontSize, weight, color: fg),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );

    return full ? SizedBox(width: double.infinity, child: button) : button;
  }
}

class _AsyncActionButton extends StatefulWidget {
  const _AsyncActionButton({
    required this.externallyLoading,
    required this.onPressed,
    required this.builder,
  });

  final bool externallyLoading;
  final VoidCallback? onPressed;
  final Widget Function(bool loading) builder;

  @override
  State<_AsyncActionButton> createState() => _AsyncActionButtonState();
}

class _AsyncActionButtonState extends State<_AsyncActionButton> {
  bool _running = false;

  Future<void> _invoke() async {
    if (_running || widget.externallyLoading || widget.onPressed == null) return;
    final dynamic callback = widget.onPressed;
    final dynamic result = Function.apply(callback, const []);
    if (result is! Future) return;
    setState(() => _running = true);
    try {
      await result;
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loading = _running || widget.externallyLoading;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: loading ? null : _invoke,
      child: widget.builder(loading),
    );
  }
}
