import 'package:flutter/material.dart';
import 'package:ghar360/core/design/app_design_extensions.dart';
import 'package:ghar360/core/design/paper/knife_icons.dart';
import 'package:ghar360/core/design/paper/paper_chrome.dart';
import 'package:ghar360/core/widgets/paper/paper_icon.dart';

/// A date or time choice in a dialog: a mint paper slip with a hand-cut
/// edge, the value in bold under its name, and a chevron that says it opens a
/// picker.
class ChoiceSlip extends StatelessWidget {
  const ChoiceSlip({
    super.key,
    required this.seed,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String seed;
  final KnifeIcon icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final design = context.design;
    final text = Theme.of(context).textTheme;
    final shape = CutBorder(seed: seed, amp: 1.5);
    return Semantics(
      button: true,
      child: Material(
        color: design.slip,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
              child: Row(
                children: [
                  PaperIcon(icon, size: 20, color: design.accent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(label, style: text.labelSmall),
                        Text(value, style: text.titleMedium),
                      ],
                    ),
                  ),
                  if (onTap != null)
                    PaperIcon(KnifeIcon.chevronDown, size: 18, color: design.textSecondary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
