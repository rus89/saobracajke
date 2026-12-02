// ABOUTME: Informational screen: app title, data source, disclaimer, and rate/feedback/privacy actions.
// ABOUTME: Centers the app identity above information, external actions, and guide replay.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:saobracajke/core/formatting/serbian_format.dart';
import 'package:saobracajke/core/models/government_sources.dart';
import 'package:saobracajke/core/theme/app_spacing.dart';
import 'package:saobracajke/core/theme/app_theme.dart';
import 'package:saobracajke/domain/models/dataset_info.dart';
import 'package:url_launcher/url_launcher.dart';

@visibleForTesting
const String portfolioUrl = 'https://rus89.github.io/serbia-open-data-website/';

const String _feedbackEmail = 'serbiaopendataapps@gmail.com';

@visibleForTesting
const String playStoreUrl =
    'https://play.google.com/store/apps/details?id=com.serbiaOpenData.saobracajke';

@visibleForTesting
const String privacyPolicyUrl =
    'https://rus89.github.io/serbia-open-data-website/privacy.html';

@visibleForTesting
bool shouldShowRateTile({bool isWeb = kIsWeb}) => !isWeb;

@visibleForTesting
bool isExternalHttpUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  return uri.scheme == 'http' || uri.scheme == 'https';
}

@visibleForTesting
Uri buildFeedbackUri(PackageInfo? info) {
  final subject = Uri.encodeComponent('Saobracajke — povratna informacija');
  final body = Uri.encodeComponent(
    info == null
        ? ''
        : 'Verzija aplikacije: v${info.version}+${info.buildNumber}\n\n',
  );
  return Uri.parse('mailto:$_feedbackEmail?subject=$subject&body=$body');
}

@visibleForTesting
SnackBar buildCopyableSnackBar(String target) {
  return SnackBar(
    content: Text(target),
    duration: const Duration(seconds: 8),
    action: SnackBarAction(
      label: 'Kopiraj',
      onPressed: () => Clipboard.setData(ClipboardData(text: target)),
    ),
  );
}

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key, this.datasetInfo, this.onReplayGuide});

  final VoidCallback? onReplayGuide;

  /// Coverage metadata of the bundled dataset; omitted when unavailable.
  final DatasetInfo? datasetInfo;

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  GovernmentSources? _governmentSources;
  bool _sourceLoadFailed = false;

  PackageInfo? _packageInfo;
  String? _versionLabel;

  @override
  void initState() {
    super.initState();
    _loadVersion();
    _loadGovernmentSources();
  }

  Future<void> _loadGovernmentSources() async {
    try {
      final sources = await GovernmentSources.load();
      if (!mounted) return;
      setState(() => _governmentSources = sources);
    } on Exception catch (_) {
      if (!mounted) return;
      setState(() => _sourceLoadFailed = true);
    }
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _packageInfo = info;
        _versionLabel = 'Verzija ${info.version}+${info.buildNumber}';
      });
    } on Exception catch (_) {
      // Version metadata is optional for information and support actions.
    }
  }

  Future<void> _openExternalUrl(BuildContext context, String url) async {
    if (!isExternalHttpUrl(url)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(buildCopyableSnackBar(url));
      }
      return;
    }
    try {
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(buildCopyableSnackBar(url));
      }
    } on Exception catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(buildCopyableSnackBar(url));
    }
  }

  Future<void> _openFeedback(BuildContext context) async {
    try {
      final ok = await launchUrl(buildFeedbackUri(_packageInfo));
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(buildCopyableSnackBar(_feedbackEmail));
      }
    } on Exception catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(buildCopyableSnackBar(_feedbackEmail));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('O aplikaciji')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Hero(theme: theme, version: _versionLabel),
              if (_governmentSources != null) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  _governmentSources!.disclaimer,
                  style: theme.textTheme.bodyLarge,
                ),
              ],
              if (_governmentSources == null && !_sourceLoadFailed)
                const LinearProgressIndicator(),
              if (_sourceLoadFailed)
                const Text('Nije moguće učitati napomenu o nezavisnosti.'),
              const SizedBox(height: AppSpacing.lg),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cards = [
                    _InfoCard(
                      theme: theme,
                      icon: Icons.info_outline,
                      title: 'O aplikaciji',
                      body:
                          'Ova aplikacija prikazuje otvorene podatke o saobraćajnim nezgodama u Srbiji, preuzete sa portala data.gov.rs. Cilj aplikacije je obrazovni — da omogući svim zainteresovanim građanima lak pristup ovim podacima.',
                    ),
                    _InfoCard(
                      theme: theme,
                      icon: Icons.gavel,
                      title: 'Napomena o nezavisnosti',
                      body:
                          'Aplikaciju razvija nezavisan izdavač Serbia Open Data i nije povezana ni sa jednim državnim organom, institucijom ili organizacijom. Podaci potiču sa portala data.gov.rs i koriste se isključivo u informativne i obrazovne svrhe. Prikazuju se u viđenom stanju, nisu za zvaničnu upotrebu i mogu biti nepotpuni ili zastareli.',
                    ),
                  ];
                  if (constraints.maxWidth >= 992) {
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: cards[0]),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(child: cards[1]),
                        ],
                      ),
                    );
                  }
                  return Column(
                    children: [
                      cards[0],
                      const SizedBox(height: AppSpacing.md),
                      cards[1],
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.md),
              _InfoCard(
                theme: theme,
                icon: Icons.open_in_new,
                title: 'Izvor podataka',
                body:
                    '${buildDataSourceBody(widget.datasetInfo)}${_governmentSources == null ? '' : '\n\n${_governmentSources!.sources.first.label}'}',
                actionLabel: 'Otvori izvor',
                onAction: _governmentSources == null
                    ? null
                    : () => _openExternalUrl(
                        context,
                        _governmentSources!.sources.first.url,
                      ),
              ),
              const SizedBox(height: AppSpacing.xxl),
              _ActionCard(
                theme: theme,
                icon: Icons.apps,
                title: 'Sve aplikacije',
                subtitle: 'Serbia Open Data — sajt izdavača',
                semanticsLabel:
                    'Otvori sve aplikacije izdavača Serbia Open Data',
                onTap: () => _openExternalUrl(context, portfolioUrl),
              ),
              if (shouldShowRateTile()) ...[
                const SizedBox(height: AppSpacing.md),
                _ActionCard(
                  theme: theme,
                  icon: Icons.star_rate,
                  title: 'Oceni aplikaciju',
                  subtitle: 'Otvori Google Play prodavnicu',
                  semanticsLabel: 'Oceni aplikaciju u Google Play prodavnici',
                  onTap: () => _openExternalUrl(context, playStoreUrl),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              _ActionCard(
                theme: theme,
                icon: Icons.mail_outline,
                title: 'Pošalji povratnu informaciju',
                subtitle: _feedbackEmail,
                semanticsLabel: 'Pošalji povratnu informaciju autoru',
                onTap: () => _openFeedback(context),
              ),
              const SizedBox(height: AppSpacing.md),
              _ActionCard(
                theme: theme,
                icon: Icons.privacy_tip_outlined,
                title: 'Politika privatnosti',
                subtitle: 'Otvori u pregledaču',
                semanticsLabel: 'Otvori politiku privatnosti u pretraživaču',
                onTap: () => _openExternalUrl(context, privacyPolicyUrl),
              ),
              if (widget.onReplayGuide != null) ...[
                const SizedBox(height: AppSpacing.md),
                _ActionCard(
                  theme: theme,
                  icon: Icons.replay,
                  title: 'Ponovi uvod',
                  subtitle: 'Kratak vodič kroz aplikaciju',
                  semanticsLabel: 'Ponovi uvod: Kratak vodič kroz aplikaciju',
                  onTap: widget.onReplayGuide!,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Body of the data source card, including dataset coverage when available.
@visibleForTesting
String buildDataSourceBody(DatasetInfo? datasetInfo) {
  const source =
      'Podaci Ministarstva unutrašnjih poslova (MUP) u ovoj aplikaciji potiču sa portala otvorenih podataka Republike Srbije (data.gov.rs).';
  if (datasetInfo == null) return source;
  final coverage =
      'Podaci od ${datasetInfo.firstDate.year}. do ${formatDate(datasetInfo.latestDate)}';
  return '$source\n\n$coverage';
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.theme,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.semanticsLabel,
    required this.onTap,
  });

  final ThemeData theme;
  final IconData icon;
  final String title;
  final String subtitle;
  final String semanticsLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      container: true,
      excludeSemantics: true,
      label: semanticsLabel,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.surface,
          boxShadow: const [
            BoxShadow(
              color: Color(0x0F000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.minTouchTarget,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Row(
                  children: [
                    Icon(icon, size: 28, color: theme.colorScheme.primary),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: theme.textTheme.titleMedium),
                          const SizedBox(height: 2),
                          Text(subtitle, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: theme.colorScheme.primary),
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

class _Hero extends StatelessWidget {
  const _Hero({required this.theme, required this.version});

  final ThemeData theme;
  final String? version;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              theme.colorScheme.primary.withValues(alpha: 0.12),
              theme.colorScheme.surface,
            ),
            theme.colorScheme.surface,
          ],
        ),
      ),
      child: Column(
        children: [
          Image.asset('assets/icon/icon.png', width: 80, height: 80),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Saobracajke',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          const Text('Serbia Open Data', textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.xs),
          const Text(
            'Saobraćajne nezgode u Srbiji',
            textAlign: TextAlign.center,
          ),
          if (version != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              version!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.theme,
    required this.icon,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
  });

  final ThemeData theme;
  final IconData icon;
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 28, color: theme.colorScheme.primary),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(body, style: theme.textTheme.bodyMedium),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  TextButton(onPressed: onAction, child: Text(actionLabel!)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
