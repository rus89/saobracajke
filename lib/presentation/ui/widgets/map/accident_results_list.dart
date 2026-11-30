// ABOUTME: Lists every locally stored accident matching the selected map filters.
// ABOUTME: Loads accessible pages and opens accident details without network access.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saobracajke/core/di/repository_providers.dart';
import 'package:saobracajke/domain/accident_types.dart';
import 'package:saobracajke/domain/models/accident_model.dart';
import 'package:saobracajke/domain/repositories/traffic_repository.dart';
import 'package:saobracajke/presentation/ui/widgets/map/accident_detail_sheet.dart';

class AccidentResultsList extends ConsumerStatefulWidget {
  const AccidentResultsList({super.key, required this.filters});

  final AccidentFilters filters;

  @override
  ConsumerState<AccidentResultsList> createState() =>
      _AccidentResultsListState();
}

class _AccidentResultsListState extends ConsumerState<AccidentResultsList> {
  static const _pageSize = 20;
  final _scrollController = ScrollController();
  List<AccidentModel> _rows = [];
  int? _total;
  int _generation = 0;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void didUpdateWidget(covariant AccidentResultsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filters != widget.filters) {
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
      _load(reset: true);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading && !reset) return;
    final generation = reset ? ++_generation : _generation;
    final filters = widget.filters;
    setState(() {
      if (reset) {
        _rows = [];
        _total = null;
      }
      _loading = true;
      _failed = false;
    });
    try {
      final repository = ref.read(repositoryProvider);
      final total = _total ?? await repository.getAccidentResultCount(filters);
      final rows = await repository.getAccidentResults(
        filters,
        offset: reset ? 0 : _rows.length,
        limit: _pageSize,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _total = total;
        _rows = [..._rows, ...rows];
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      localeForSubtree: const Locale('sr', 'RS'),
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.all(16),
        itemCount: _rows.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Semantics(
              liveRegion: true,
              header: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _total == null
                      ? 'Rezultati nezgoda'
                      : 'Ukupno nezgoda: $_total',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            );
          }
          if (index <= _rows.length) return _row(_rows[index - 1]);
          if (_loading) {
            return Semantics(
              liveRegion: true,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Učitavanje nezgoda…'),
              ),
            );
          }
          if (_failed) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: true,
                  child: const Text('Nezgode nije moguće učitati.'),
                ),
                TextButton(
                  onPressed: _load,
                  child: const Text('Pokušaj ponovo'),
                ),
              ],
            );
          }
          if (_total == 0) {
            return Semantics(
              liveRegion: true,
              child: const Text('Nema nezgoda za izabrane filtere.'),
            );
          }
          if (_rows.length < (_total ?? 0)) {
            return OutlinedButton(
              onPressed: _load,
              child: const Text('Učitaj još'),
            );
          }
          return const SizedBox.shrink();
        },
      ),
    );
  }

  Widget _row(AccidentModel accident) {
    final type = AccidentTypes.displayLabel(
      AccidentTypes.normalize(accident.type),
    );
    final date =
        '${accident.date.day}.${accident.date.month}.${accident.date.year}';
    final time =
        '${accident.date.hour}:${accident.date.minute.toString().padLeft(2, '0')}';
    void openDetails() {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => AccidentDetailSheet(accident: accident),
      );
    }

    return Semantics(
      button: true,
      label: '$type, $date, $time, ${accident.department}, ${accident.station}',
      hint: 'Otvori detalje nezgode',
      onTap: openDetails,
      excludeSemantics: true,
      child: InkWell(
        onTap: openDetails,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(type, style: Theme.of(context).textTheme.titleSmall),
              Text('$date u $time'),
              Text('${accident.department} · ${accident.station}'),
              const Divider(),
            ],
          ),
        ),
      ),
    );
  }
}
