// ABOUTME: Loads the bundled government disclaimer and official source links.
// ABOUTME: Keeps About content aligned with the reviewed store listing manifest.
import 'dart:convert';

import 'package:flutter/services.dart';

class GovernmentSources {
  const GovernmentSources({required this.disclaimer, required this.sources});

  final String disclaimer;
  final List<GovernmentSource> sources;

  static Future<GovernmentSources> load() async {
    final json =
        jsonDecode(
              await rootBundle.loadString(
                'assets/government_sources.json',
                cache: false,
              ),
            )
            as Map<String, dynamic>;
    return GovernmentSources(
      disclaimer: json['disclaimer'] as String,
      sources: (json['sources'] as List<dynamic>).map((entry) {
        final source = entry as Map<String, dynamic>;
        return GovernmentSource(
          label: source['label'] as String,
          url: source['url'] as String,
        );
      }).toList(),
    );
  }
}

class GovernmentSource {
  const GovernmentSource({required this.label, required this.url});

  final String label;
  final String url;
}
