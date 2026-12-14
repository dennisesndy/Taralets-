import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text.dart';
import '../../../../shared/widgets/back_button_tile.dart';
import '../../data/commute_models.dart';
import '../../data/commute_repository.dart';

/// Shared post-meetup journey. Kept separate from each member's commute to
/// the meeting point; its origin is the group's common meeting location.
class GroupCommutePlannerScreen extends ConsumerStatefulWidget {
  const GroupCommutePlannerScreen({super.key, required this.trip});
  final Map<String, dynamic> trip;

  @override
  ConsumerState<GroupCommutePlannerScreen> createState() => _GroupCommutePlannerScreenState();
}

class _GroupCommutePlannerScreenState extends ConsumerState<GroupCommutePlannerScreen> {
  late final CommutePlace _origin = CommutePlace(
    name: widget.trip['meetup']?.toString() ?? 'Meeting point',
    point: LatLng((widget.trip['latitude'] as num?)?.toDouble() ?? 14.5896,
      (widget.trip['longitude'] as num?)?.toDouble() ?? 120.9753),
  );
  CommutePlace _destination = sampleCommutePlaces.last;
  List<CommuteRoute> _routes = [];
  final Map<String, String> _votes = {};
  String? _finalized;
  int _memberIndex = 0;
  bool _loading = false;
  String? _error;
  static const _members = ['You', 'Ana', 'Paola', 'Jewelle'];

  int _fare(CommuteRoute route) => CommuteFareRules.estimate(route, PassengerType.regular).low.round();
  CommuteRoute? get _recommended {
    if (_routes.isEmpty) return null;
    final fastest = _routes.map((route) => route.totalMinutes).reduce((a, b) => a < b ? a : b);
    final practical = _routes.where((route) => route.totalMinutes <= fastest * 1.25).toList();
    practical.sort((a, b) => _fare(a).compareTo(_fare(b)));
    return practical.first;
  }

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; _finalized = null; _votes.clear(); });
    try {
      final routes = await ref.read(commuteRepositoryProvider).findRoutes(_origin, _destination);
      if (mounted) setState(() { _routes = routes; _loading = false; if (routes.isEmpty) _error = 'No routes found for this destination.'; });
    } catch (_) { if (mounted) setState(() { _loading = false; _error = 'Could not load shared routes. Try again.'; }); }
  }

  Future<void> _chooseDestination() async {
    final place = await showModalBottomSheet<CommutePlace>(context: context, builder: (context) => SafeArea(
      child: ListView(padding: const EdgeInsets.all(16), shrinkWrap: true,
        children: [for (final item in sampleCommutePlaces.where((p) => p.name != _origin.name))
          ListTile(leading: const Icon(Icons.place_outlined, color: AppColors.orange), title: Text(item.name), onTap: () => Navigator.pop(context, item))],
      ),
    ));
    if (place != null && mounted) { setState(() => _destination = place); _load(); }
  }

  int get _leadingVotes => _votes.values.where((id) => id == _groupPreferred?.id).length;
  CommuteRoute? get _groupPreferred {
    if (_votes.isEmpty || _routes.isEmpty) return null;
    final counts = <String, int>{};
    for (final route in _votes.values) { counts.update(route, (count) => count + 1, ifAbsent: () => 1); }
    final maxVotes = counts.values.reduce((a, b) => a > b ? a : b);
    final winners = counts.entries.where((e) => e.value == maxVotes).map((e) => e.key).toSet();
    return _routes.where((route) => winners.contains(route.id)).first;
  }

  @override
  Widget build(BuildContext context) {
    final recommendation = _recommended;
    final preferred = _groupPreferred;
    return Scaffold(backgroundColor: AppColors.bg, body: SafeArea(child: CustomScrollView(slivers: [
      SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(18, 14, 20, 14), child: Row(children: [
        BackButtonTile(onTap: () => Navigator.of(context).maybePop()), const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Group commute', style: AppText.ui(20, FontWeight.w900, color: AppColors.navy)),
          Text('Plan the shared journey after meeting', style: AppText.ui(12, FontWeight.w500, color: AppColors.muted)),
        ])),
      ]))),
      SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
        child: Column(children: [ListTile(leading: const Icon(Icons.group, color: AppColors.navy), title: const Text('Shared origin'), subtitle: Text(_origin.name)),
          const Divider(height: 1), ListTile(onTap: _chooseDestination, leading: const Icon(Icons.flag, color: AppColors.orange), title: const Text('Next destination'), subtitle: Text(_destination.name), trailing: const Icon(Icons.edit_location_alt_outlined))]),
      ))),
      SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(18, 18, 18, 8), child: Text('Available routes', style: AppText.ui(17, FontWeight.w900, color: AppColors.navy)))),
      if (_loading) const SliverToBoxAdapter(child: Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(color: AppColors.orange))))
      else if (_error != null) SliverToBoxAdapter(child: Center(child: Column(children: [Text(_error!), TextButton(onPressed: _load, child: const Text('Try again'))])))
      else SliverList(delegate: SliverChildBuilderDelegate((context, index) {
        final route = _routes[index]; final isApp = route.id == recommendation?.id; final isPreferred = route.id == preferred?.id; final count = _votes.values.where((id) => id == route.id).length;
        return Card(margin: const EdgeInsets.fromLTRB(18, 4, 18, 8), color: Colors.white, child: Padding(padding: const EdgeInsets.all(13), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Text(route.name, style: AppText.ui(14, FontWeight.w800, color: AppColors.navy))), if (isApp) const _Tag('APP PICK', AppColors.blueSoft, AppColors.navy), if (isPreferred) const _Tag('GROUP PICK', AppColors.greenSoft, AppColors.greenText)]),
          const SizedBox(height: 5), Text('${route.totalMinutes} min · ${route.transfers} transfers · ₱${_fare(route)}+ per person', style: AppText.ui(12, FontWeight.w600, color: AppColors.muted)),
          const SizedBox(height: 8), Row(children: [Text('$count vote${count == 1 ? '' : 's'}', style: AppText.ui(11, FontWeight.w700, color: AppColors.text)), const Spacer(), TextButton(onPressed: _finalized == null ? () => setState(() => _votes[_members[_memberIndex]] = route.id) : null, child: Text(_votes[_members[_memberIndex]] == route.id ? 'Your vote' : 'Vote'))]),
        ])));
      }, childCount: _routes.length)),
      if (_routes.isNotEmpty) SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DropdownButton<int>(value: _memberIndex, isExpanded: true, items: List.generate(_members.length, (i) => DropdownMenuItem(value: i, child: Text('Voting as ' + _members[i]))), onChanged: (i) { if (i != null) setState(() => _memberIndex = i); }),
        Text(preferred == null ? 'Group preference: waiting for votes' : 'Group preference: ${preferred.name} (${_leadingVotes} votes)', style: AppText.ui(12, FontWeight.w800, color: AppColors.greenText)),
        if (_votes.length < _members.length) Text('Waiting for ${_members.length - _votes.length} member vote(s). Ties keep the first tied route as the displayed leader.', style: AppText.ui(10, FontWeight.w500, color: AppColors.muted)),
        const SizedBox(height: 8),
        FilledButton(onPressed: preferred == null ? null : () => setState(() => _finalized = preferred.id), child: Text(_finalized == null ? 'Finalize group-preferred route' : 'Finalized: ${_routes.firstWhere((r) => r.id == _finalized).name}')),
        const SizedBox(height: 8), Text('Prototype voting is stored on this device only; connect a shared backend before multi-device use.', textAlign: TextAlign.center, style: AppText.ui(10, FontWeight.w500, color: AppColors.muted)),
        const SizedBox(height: 24),
      ]))),
    ])));
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, this.background, this.foreground);
  final String label; final Color background; final Color foreground;
  @override Widget build(BuildContext context) => Container(margin: const EdgeInsets.only(left: 5), padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4), decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(8)), child: Text(label, style: AppText.ui(8, FontWeight.w800, color: foreground)));
}
