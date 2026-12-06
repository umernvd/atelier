import 'package:flutter/material.dart';

import '../theme/theme.dart';

class NeoBrutalistControlButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final Color backgroundColor;
  final Color iconColor;
  final double size;
  final String? tooltip;
  final String? semanticLabel;

  const NeoBrutalistControlButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.backgroundColor = Colors.white,
    this.iconColor = AppTheme.ink,
    this.size = 64,
    this.tooltip,
    this.semanticLabel,
  });

  @override
  State<NeoBrutalistControlButton> createState() =>
      _NeoBrutalistControlButtonState();
}

class _NeoBrutalistControlButtonState extends State<NeoBrutalistControlButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    Widget button = AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      transform: Matrix4.translationValues(
        _isPressed ? 4.0 : 0.0,
        _isPressed ? 4.0 : 0.0,
        0.0,
      ),
      decoration: BoxDecoration(
        color: widget.backgroundColor,
        border: Border.all(color: AppTheme.ink, width: 3),
        boxShadow: _isPressed
            ? []
            : [const BoxShadow(color: AppTheme.ink, offset: Offset(4, 4))],
      ),
      child: Center(child: Icon(widget.icon, color: widget.iconColor)),
    );

    if (widget.tooltip != null) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }

    return Semantics(
      button: true,
      enabled: widget.onPressed != null,
      label: widget.semanticLabel ?? widget.tooltip,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: GestureDetector(
          onTapDown: widget.onPressed == null
              ? null
              : (_) => setState(() => _isPressed = true),
          onTapUp: (_) {
            setState(() => _isPressed = false);
            widget.onPressed?.call();
          },
          onTapCancel: () => setState(() => _isPressed = false),
          child: button,
        ),
      ),
    );
  }
}
