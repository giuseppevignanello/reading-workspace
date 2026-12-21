import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'reader_links.dart';

class PremiumLink extends StatelessWidget {
  const PremiumLink({
    super.key,
    this.landingUrl = const String.fromEnvironment('QUOLIVRA_PREMIUM_URL'),
  });

  final String landingUrl;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(landingUrl);
    final available =
        uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment;
    return ListTile(
      leading: const Icon(Icons.workspace_premium_outlined),
      title: Text(tr(context, 'Quolivra Premium')),
      subtitle: Text(
        tr(
          context,
          available ? 'Opens in your browser' : 'Coming soon on the web',
        ),
      ),
      trailing: available ? const Icon(Icons.open_in_new) : null,
      enabled: available,
      onTap: available ? () => openExternalLink(context, uri) : null,
    );
  }
}
