// ABOUTME: Shows dismissible screen tips and help that remains available afterward.
// ABOUTME: Explains shared filters, historical comparisons, map clusters, and offline results.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saobracajke/presentation/logic/onboarding_provider.dart';

enum GuidanceTopic {
  overview(
    'Godina i policijska uprava',
    'Izaberite godinu i upravu. Isti izbor važi za mapu i listu.',
    'Filteri važe i za mapu i listu. Procenti porede isti period prethodne godine kada postoji uporediv obuhvat. Delimična godina i meseci van dostupnog obuhvata su označeni; broj nezgoda nije broj stradalih osoba.',
    'Pomoć za pregled',
  ),
  map(
    'Grupe, lokacije i lista',
    'Približite grupe za lokacije. Dodirnite oznaku za detalje ili otvorite Listu.',
    'Brojevi označavaju grupe nezgoda. Približite mapu za pojedinačne oznake i dodirnite ih za detalje. Filteri za stanicu, mesec i težinu važe i u listi. Lista radi bez interneta i uključuje nezgode bez koordinata; podloga mape zahteva internet.',
    'Pomoć za mapu i listu',
  );

  const GuidanceTopic(this.title, this.tip, this.body, this.helpLabel);
  final String title;
  final String tip;
  final String body;
  final String helpLabel;
}

class GuidanceButton extends StatelessWidget {
  const GuidanceButton({super.key, required this.topic});
  final GuidanceTopic topic;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: topic.helpLabel,
    icon: const Icon(Icons.help_outline),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(topic.title),
        content: SingleChildScrollView(child: Text(topic.body)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Zatvori'),
          ),
        ],
      ),
    ),
  );
}

class ScreenGuidance extends ConsumerWidget {
  const ScreenGuidance({super.key, required this.topic});
  final GuidanceTopic topic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(onboardingProvider).dismissed.contains(topic.name)) {
      return const SizedBox.shrink();
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    topic.title,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(topic.tip),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Sakrij savet',
              icon: const Icon(Icons.close),
              onPressed: () async {
                try {
                  await ref
                      .read(onboardingProvider.notifier)
                      .dismiss(topic.name);
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Savet nije sačuvan. Pokušajte ponovo.'),
                      ),
                    );
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
