import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

/// Small shared pieces of the "Night to Sunrise" look, so every screen uses
/// the same shapes: soft filled fields, soft cards and navy/pale-blue chips.

/// Soft filled input: no border until focused, primary ring when focused.
InputDecoration appInputDecoration({
  required String hint,
  required IconData icon,
  Widget? suffix,
  String? helper,
}) {
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
  const none = Colors.transparent;
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: AppColors.secondaryText, fontSize: 16),
    helperText: helper,
    helperStyle: TextStyle(color: AppColors.secondaryText, fontSize: 12),
    prefixIcon: Icon(icon, color: AppColors.primaryInk),
    suffixIcon: suffix,
    filled: true,
    fillColor: AppColors.cardBg,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    border: border(none, 0),
    enabledBorder: border(none, 0),
    focusedBorder: border(AppColors.primaryInk, 2),
    errorBorder: border(AppColors.alert, 1.5),
    focusedErrorBorder: border(AppColors.alert, 2),
  );
}

/// Small bold label above a field or a section.
class AppLabel extends StatelessWidget {
  const AppLabel(this.text, {super.key, this.bottom = 8});
  final String text;
  final double bottom;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.darkNavy,
          ),
        ),
      );
}

/// Back arrow + page title (+ optional trailing widget), 48dp touch targets.
class AppBackHeader extends StatelessWidget {
  const AppBackHeader({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
    this.showBack = true,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (showBack)
          IconButton(
            tooltip: 'Back',
            onPressed: onBack ?? () => Navigator.maybePop(context),
            constraints: const BoxConstraints.tightFor(width: 48, height: 48),
            icon: Icon(Icons.arrow_back_ios_new_rounded,
                size: 20, color: AppColors.darkNavy),
          ),
        Expanded(
          child: Semantics(
            header: true,
            child: Padding(
              padding: EdgeInsets.only(left: showBack ? 4 : 0),
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppColors.darkNavy,
                ),
              ),
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Rounded soft-surface container used for rows, tiles and stat cards.
class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    this.onTap,
    this.radius = 16,
    this.minHeight = 0,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;
  final double minHeight;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      constraints: BoxConstraints(minHeight: minHeight),
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? AppColors.cardBg,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: onTap,
        child: box,
      ),
    );
  }
}

/// Selection chip: navy (light) / pale blue (dark) when selected,
/// plain outline otherwise.
class AppChoiceChip extends StatelessWidget {
  const AppChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.minHeight = 52,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final double minHeight;

  static const Color paleBlue = Color(0xFFBFE0FB);

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill = dark ? paleBlue : AppColors.lightText;
    final content = selected
        ? (dark ? AppColors.darkOnPrimary : Colors.white)
        : AppColors.darkNavy;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: minHeight),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? fill : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? fill : AppColors.border,
              width: selected ? 1 : 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: content),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: content,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Plain back arrow with a 48dp touch target (no box around it).
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Back',
        onPressed: onPressed ?? () => Navigator.maybePop(context),
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        icon: Icon(Icons.arrow_back_ios_new_rounded,
            size: 20, color: AppColors.darkNavy),
      );
}
