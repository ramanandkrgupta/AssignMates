import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../controllers/college_controller.dart';
import '../models/college_model.dart';
import '../providers/auth_provider.dart';
import '../providers/writer_provider.dart';
import '../themes/form.dart';
import '../utils/place.dart';
import 'run_action.dart';

/// Choose a city, then search for a college or add a missing one.
class CollegePicker extends ConsumerStatefulWidget {
  final College? selected;
  final void Function(College) onPicked;

  const CollegePicker({super.key, this.selected, required this.onPicked});

  @override
  ConsumerState<CollegePicker> createState() => _CollegePickerState();
}

class _CollegePickerState extends ConsumerState<CollegePicker> {
  static const _maxResults = 20;

  late final _otherCity = TextEditingController(
      text: serviceCities.contains(widget.selected?.city) ? '' : widget.selected?.city);
  final _search = TextEditingController();
  late String? _city = widget.selected == null
      ? null
      : serviceCities.contains(widget.selected!.city)
          ? widget.selected!.city
          : 'Other';
  bool _adding = false;

  String get _cityName => canonicalCity(_city == 'Other' ? _otherCity.text : _city);

  @override
  void dispose() {
    _otherCity.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final uid = ref.read(authStateProvider).value?.uid;
    if (uid == null) return;
    setState(() => _adding = true);
    await runAction(context, () async {
      final college =
          await ref.read(collegeControllerProvider).findOrAdd(_search.text, _cityName, addedBy: uid);
      widget.onPicked(college);
    });
    if (mounted) setState(() => _adding = false);
  }

  @override
  Widget build(BuildContext context) {
    final city = placeKey(_cityName);
    final query = _search.text.trim();
    final all = ref.watch(collegesProvider).value ?? const <College>[];
    final found = all.where((c) => placeKey(c.city) == city && c.matches(query)).take(_maxResults).toList();
    final isListed = found.any((c) => placeKey(c.name) == placeKey(query));

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text('Your city', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final city in [...serviceCities, 'Other'])
              ChoiceChip(
                label: Text(city),
                selected: _city == city,
                onSelected: (_) => setState(() => _city = city),
              ),
          ],
        ),
        if (_city == 'Other') ...[
          const SizedBox(height: 12),
          TextField(
            controller: _otherCity,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'City name'),
          ),
        ],
        if (city.length >= 3) ...[
          const SizedBox(height: 24),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.words,
            maxLength: 100,
            decoration: const InputDecoration(
              labelText: 'Search your college',
              hintText: 'Name or short form, such as SGSITS',
              prefixIcon: Icon(Icons.search),
              counterText: '',
            ),
          ),
          const SizedBox(height: 8),
          for (final college in found)
            ListTile(
              leading: const Icon(Icons.school_outlined),
              title: Text(college.name),
              selected: widget.selected?.id == college.id,
              trailing: widget.selected?.id == college.id ? const Icon(Icons.check_circle) : null,
              onTap: () => widget.onPicked(college),
            ),
          if (placeKey(query).length >= 3 && !isListed)
            Card(
              color: brandColor.withValues(alpha: 0.12),
              elevation: 0,
              child: ListTile(
                leading: _adding
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.add),
                title: Text('Add "$query"'),
                subtitle: const Text('Not in the list? Write the full official name, then tap here.'),
                onTap: _adding ? null : _add,
              ),
            )
          else if (query.isEmpty && found.isEmpty)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Type your college name to find or add it.'),
            ),
        ],
      ],
    );
  }
}

/// Opens the picker as its own page. Returns the college, or null.
Future<College?> pickCollege(BuildContext context, {College? selected}) => Navigator.push<College>(
      context,
      MaterialPageRoute(
        builder: (context) => Theme(
          data: formTheme,
          child: Scaffold(
            appBar: AppBar(title: const Text('Choose college')),
            body: SafeArea(
              child: CollegePicker(selected: selected, onPicked: (college) => Navigator.pop(context, college)),
            ),
          ),
        ),
      ),
    );
