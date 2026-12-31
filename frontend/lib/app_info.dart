import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/material.dart';
import 'design.dart';
import 'db/session.dart';

const _privacy = [
  (
    'Who uses Oral Sentry',
    'Oral Sentry is a clinical workspace for dental teams. The clinic that creates a patient record manages it. Contact the treating clinic about access, corrections, retention or deletion.',
  ),
  (
    'What is recorded',
    'The app processes clinician account details, patient identifiers, demographics, medical and examination history, photographs and screening results. Use the minimum information needed for care.',
  ),
  (
    'Where the information goes',
    'The app sends records and selected images to the configured clinical server for storage, analysis and reporting. The server may use a database, private file storage and an email provider for account recovery. The email provider receives the account address and verification code.',
  ),
  (
    'Who can see records',
    'The clinician who created a record and authorized members of the configured clinical team can review it. Image links provide temporary access. Keep them private.',
  ),
  (
    'This device',
    'The app saves preferences and some profile details on this device. Sign-in details are stored in encrypted storage on Android and in the current browser tab on the web. Sign out on shared devices. Downloaded files and printed reports remain outside the app after sign-out.',
  ),
  (
    'Camera and images',
    'Select a file or grant camera access when adding a photograph. Confirm the patient has given any required consent before uploading. You can change camera permissions in the browser or device settings.',
  ),
  (
    'Requests and retention',
    'Signing out does not delete clinical records. Ask the treating clinic about its retention policy or how to make a privacy request. Include only the details needed to identify your request.',
  ),
];

const _terms = [
  (
    'Authorized use',
    'Use this workspace only for work your clinic has authorized. Use your own account, keep passwords and verification codes private, and sign out when you finish.',
  ),
  (
    'Patient records',
    'Confirm the patient identity and check the information you enter. Follow your clinic’s consent and confidentiality procedures before collecting, uploading or sharing photographs or reports.',
  ),
  (
    'Screening and review',
    'The model produces a screening estimate. It cannot establish a diagnosis. A qualified clinician must review the findings and decide what care is appropriate.',
  ),
  (
    'Sharing and exports',
    'Only share records with authorized recipients. Protect downloaded files, printed copies and temporary image links. Follow your clinic’s retention and secure disposal procedures.',
  ),
  (
    'Access and support',
    'Do not attempt to access another team’s records or interfere with the service. If a record looks incorrect or you suspect unauthorized access, stop using the affected record and contact your clinic administrator.',
  ),
];

class PolicyLinks extends StatelessWidget {
  const PolicyLinks({super.key, this.footer = false});
  final bool footer;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (route, label) in const [
            ('/privacy', 'Privacy Policy'),
            ('/terms', 'Terms & Conditions'),
          ])
            TextButton(
              onPressed: () => Navigator.pushNamed(context, route),
              style: TextButton.styleFrom(
                foregroundColor: context.palette.secondary,
                textStyle: const TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 9),
              ),
              child: Text(label, textAlign: TextAlign.center),
            ),
        ],
      ),
      if (footer)
        Text(
          '© ${DateTime.now().year} Saveetha Oral Sentry',
          textAlign: TextAlign.center,
          style: TextStyle(color: context.palette.secondary, fontSize: 12),
        ),
    ],
  );
}

class AppInfoPage extends StatelessWidget {
  const AppInfoPage(this.page, {super.key});
  final String page;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final privacy = page == '/privacy';
    final missing = page == '/404';
    final title = missing
        ? 'Page not found'
        : privacy
        ? 'Privacy Policy'
        : 'Terms & Conditions';
    void leave() {
      final nav = Navigator.of(context);
      if (nav.canPop()) {
        nav.pop();
      } else {
        nav.pushReplacementNamed(
          Session.instance.isLoggedIn ? '/dashboard' : '/',
        );
      }
    }

    return Title(
      color: palette.brand,
      title: '$title | Saveetha Oral Sentry',
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: leave),
          title: const Text('Saveetha Oral Sentry'),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 40),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(title, style: palette.header),
                    ),
                    const SizedBox(height: 22),
                    if (missing) ...[
                      const Text(
                        'This link is unavailable. Open the app and choose a section to continue.',
                      ),
                      const SizedBox(height: 20),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton(
                          onPressed: leave,
                          child: const Text('Return to app'),
                        ),
                      ),
                    ] else ...[
                      for (final (heading, body)
                          in privacy ? _privacy : _terms) ...[
                        Semantics(
                          header: true,
                          child: Text(heading, style: palette.section),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          body,
                          style: TextStyle(
                            color: palette.ink,
                            fontSize: 16,
                            height: 1.55,
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProfileEmail extends StatelessWidget {
  const ProfileEmail(this.address, {super.key, required this.style});
  final String address;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    if (address.isEmpty || !address.contains('@')) {
      return Text('N/A', style: style);
    }
    return Semantics(
      link: true,
      child: InkWell(
        onTap: () async {
          try {
            if (await launchUrl(Uri(scheme: 'mailto', path: address))) return;
          } catch (_) {
            // The device may not have an email application.
          }
          if (!context.mounted) return;
          await showClinicalDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Email address'),
              content: SelectableText(address),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
              ],
            ),
          );
        },
        child: Text(
          address,
          style: style.copyWith(
            decoration: TextDecoration.underline,
            decorationColor: style.color,
          ),
        ),
      ),
    );
  }
}
