import 'package:flutter/material.dart';

/// Shared visual vocabulary for the local workspace destinations.
class WorkspaceHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget? actions;

  const WorkspaceHeader({
    super.key,
    required this.title,
    required this.icon,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.primaryContainer, colors.surfaceContainerLow],
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: colors.onPrimaryContainer, size: 30),
          const SizedBox(height: 18),
          Text(
            title,
            style: theme.textTheme.headlineMedium?.copyWith(
              color: colors.onPrimaryContainer,
              fontWeight: FontWeight.w700,
              letterSpacing: -.8,
            ),
          ),
          if (actions != null) ...[const SizedBox(height: 18), actions!],
        ],
      ),
    );
  }
}

class WorkspacePanel extends StatelessWidget {
  final Widget child;
  const WorkspacePanel({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card.outlined(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  );
}

class WorkspaceSection extends StatelessWidget {
  final String title;
  final Widget? action;
  const WorkspaceSection({super.key, required this.title, this.action});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.4),
          ),
        ),
        if (action != null)
          Flexible(
            child: Align(alignment: Alignment.centerRight, child: action!),
          ),
      ],
    ),
  );
}
