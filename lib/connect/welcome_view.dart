import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/theme.dart';
import 'add_folder.dart';

/// The first screen, before any library has been added.
class WelcomeView extends ConsumerWidget {
  const WelcomeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Grimoire', style: text.displaySmall?.copyWith(color: GrimoireColors.accent)),
                const SizedBox(height: 8),
                Text(
                  'Your tabletop library, on your Mac. Add a library to begin - you can '
                  'add more later and switch between them.',
                  style: text.bodyLarge?.copyWith(color: GrimoireColors.textDim),
                ),
                const SizedBox(height: 32),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _Choice(
                        icon: Icons.dns_outlined,
                        title: 'Connect to a server',
                        body:
                            'Use a Grimoire server you, a friend or your GM already runs. '
                            'Got an invite from your GM? Paste the link there.',
                        onTap: () => context.go('/connect'),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _Choice(
                        icon: Icons.folder_outlined,
                        title: 'Use a folder on this Mac',
                        body:
                            'Your PDFs, organised the Grimoire way (a folder per system). '
                            'No server to set up, and nothing in the folder is changed.',
                        onTap: () => addLocalFolder(context, ref),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.icon, required this.title, required this.body, this.onTap});

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: GrimoireColors.border),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: enabled ? GrimoireColors.accent : GrimoireColors.textMuted),
                const SizedBox(height: 12),
                Text(title, style: text.titleMedium),
                const SizedBox(height: 6),
                Text(body, style: text.bodySmall?.copyWith(color: GrimoireColors.textDim)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
