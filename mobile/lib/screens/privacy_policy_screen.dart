import 'package:flutter/material.dart';

import '../design.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: context.colors.canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Privacy policy'),
      ),
      body: ScribeSheet(
        children: [
          Text(
            'Effective date: 28 December 2026',
            style: context.type.metadata,
          ),
          Text(
            'RackPeek works with an inventory stored on this device, or with a RackPeek server that you choose and operate.',
            style: context.type.body,
          ),
          _PolicySection(
            title: 'Information the app uses',
            body:
                'Your inventory is stored on this device so you can view and edit it offline. If you connect to a server, its address and the API key you enter are also saved in secure storage on this device. The app sends the API key with requests to that server. Inventory is received from the server and shown in the app, and changes you make while connected are sent back to it. Changes made in offline mode are only sent if you connect to a server and choose to upload them. If you export the inventory, the file goes only where you choose to save or send it. Links you tap open in your browser, outside the app. The RackPeek app publisher does not receive this information through an app-operated service. Your server operator may keep its own logs and inventory.',
          ),
          _PolicySection(
            title: 'Network security',
            body:
                'Use HTTPS when your server supports it. With unencrypted HTTP, your API key and inventory traffic may be visible to other systems on the network. Only connect to a server you trust.',
          ),
          _PolicySection(
            title: 'Analytics and tracking',
            body:
                'The current app does not include advertising, analytics, or cross-app tracking features.',
          ),
          _PolicySection(
            title: 'Your choices',
            body:
                'Choose Use offline mode in settings to remove the saved server address and API key from this device. This does not delete the inventory stored on this device or information on your RackPeek server.',
          ),
          _PolicySection(
            title: "Children's privacy",
            body:
                'RackPeek is a general-purpose infrastructure inventory tool and is not designed for children.',
          ),
          _PolicySection(
            title: 'Contact',
            body:
                'For privacy questions, contact the app publisher through the project support page at github.com/Timmoth/RackPeek/issues.',
          ),
        ],
      ),
    );
  }
}

class _PolicySection extends StatelessWidget {
  const _PolicySection({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return SurfacePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: context.type.sectionLabel),
          const SizedBox(height: ScribeSpacing.relatedGap),
          Text(body, style: context.type.body),
        ],
      ),
    );
  }
}
