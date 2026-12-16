import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/constants/app_text.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/time_utils.dart';
import '../../../../core/utils/activity_category_helper.dart';
import '../../../../repositories/repository_providers.dart';
import '../../../../repositories/trip_repository.dart';
import '../../../../shared/widgets/app_icons.dart';
import '../../../../shared/widgets/avatar.dart';
import '../../../../shared/widgets/back_button_tile.dart';
import '../../../../shared/widgets/step_bar.dart';
import '../../../../shared/widgets/taralets_button.dart';
import '../../../../shared/widgets/taralets_field.dart';
import '../../../../shared/widgets/taralets_text_field.dart';
import '../../../profile/providers/preferences_provider.dart';
// FIX: Idinagdag ang profile preferences repo para ma-save ang prefs ni leader
import '../../../profile/data/profile_preferences_repository.dart';
import '../../data/models/trip_models.dart';
import '../../data/budget_ranges.dart';

class CreateTripScreen extends ConsumerStatefulWidget {
  const CreateTripScreen({
    super.key,
    this.initialLocationName,
    this.initialLatitude,
    this.initialLongitude,
    this.sourceItineraryId,
  });

  final String? initialLocationName;
  final double? initialLatitude;
  final double? initialLongitude;
  final String? sourceItineraryId;

  @override
  ConsumerState<CreateTripScreen> createState() => _CreateTripScreenState();
}

class _Member {
  _Member(this.name, this.role, this.joined);
  final String name;
  final String role;
  bool joined;
}

class _CreateTripScreenState extends ConsumerState<CreateTripScreen> {
  static const _titles = [
    'Create a Trip',
    'Invite Members',
    'Group Preferences',
    'Review Trip',
  ];

  final List<String> _activityOptions = [
    "Accommodations",
    "Cafes",
    "Desserts / Bakeries",
    "Restaurant / Eatery",
    "Museums",
    "Church / Religious Site",
    "Parks / Plazas",
    "Historical / Tourist Site",
    "Shopping / Retail",
    "Health / Wellness",
    "Entertainment / Leisure",
    "Nightlife / Bars",
    "Government / Services",
    "Others",
  ];

  final List<String> _dietaryOptions = [
    'None',
    'Halal',
    'Vegan',
    'Budget-Friendly',
  ];

  final List<String> _accessibilityOptions = [
    'Good for children',
    'Pet friendly',
    'Wheelchair accessible',
  ];

  static const Map<String, String> _activityEmoji = {
    "Accommodations": '🏨',
    "Cafes": '☕',
    "Desserts / Bakeries": '🧁',
    "Restaurant / Eatery": '🍽️',
    "Museums": '🏛️',
    "Church / Religious Site": '⛪',
    "Parks / Plazas": '🌳',
    "Historical / Tourist Site": '🗺️',
    "Shopping / Retail": '🛍️',
    "Health / Wellness": '💆',
    "Entertainment / Leisure": '🎡',
    "Nightlife / Bars": '🍸',
    "Government / Services": '🏢',
    "Others": '📍',
  };

  static const Map<String, String> _dietaryEmoji = {
    'None': '🍽️',
    'Halal': '🥙',
    'Vegan': '🥗',
    'Budget-Friendly': '💸',
  };

  int _step = 1;
  bool _submitting = false;
  late final String _code = generateRoomCode();
  String? _createdTripId;
  Trip? _createdTrip;
  Timer? _membersPollTimer;

  final _name = TextEditingController(text: '');
  final _desc = TextEditingController();
  DateTime? _date;
  int _durationDays = 1;
  TimeOfDay _meetupTime = const TimeOfDay(hour: 14, minute: 30);
  TimeOfDay _wrapTime = const TimeOfDay(hour: 20, minute: 0);

  late final String _selected =
      widget.initialLocationName ?? 'Plaza Roma, Intramuros';

  final _username = TextEditingController();
  final List<_Member> _members = [];

  late List<String> _cats;
  late List<String> _dietary;
  TripBudgetRange _budgetRange = tripBudgetRanges[2];
  final List<String> _accessibility = [];

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(userPreferencesProvider);
    _cats = prefs.activityTags
        .map((tag) => matchActivityCategoryOption(tag, _activityOptions))
        .whereType<String>()
        .toSet()
        .toList();
    _dietary = List.of(prefs.dietary);

    final user = ref
        .read(currentUserProvider)
        .maybeWhen(data: (u) => u, orElse: () => null);
    if (user != null) {
      _members.add(_Member(user.firstName, 'Leader', true));
    }
  }

  @override
  void dispose() {
    _membersPollTimer?.cancel();
    _name.dispose();
    _desc.dispose();
    _username.dispose();
    super.dispose();
  }

  void _startPollingMembers() {
    _membersPollTimer?.cancel();
    _membersPollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (_createdTripId == null || !mounted || _step != 2) return;

      try {
        final updatedTrip = await ref
            .read(tripRepositoryProvider)
            .getTrip(_createdTripId!);

        if (mounted && updatedTrip.members.isNotEmpty) {
          setState(() {
            _members.clear();
            for (final m in updatedTrip.members) {
              final displayName = m.name.isNotEmpty ? m.name : m.username;
              _members.add(
                _Member(
                  displayName.isNotEmpty ? displayName : 'Member',
                  m.isLeader ? 'Leader' : 'Member',
                  true,
                ),
              );
            }
          });
        }
      } catch (_) {}
    });
  }

  void _back() {
    if (_step == 1) {
      context.canPop() ? context.pop() : context.go(AppRoutes.home);
    } else {
      if (_step == 3) {
        _startPollingMembers();
      }
      setState(() => _step--);
    }
  }

  Future<void> _next() async {
    // FIX: Guard against double-tapping which causes duplicated trips and mismatched codes!
    if (_submitting) return;

    if (_step == 1) {
      final now = manilaWallNow();
      final date = _date ?? now;
      final scheduled = DateTime(date.year, date.month, date.day,
          _meetupTime.hour, _meetupTime.minute);
      if (!scheduled.isAfter(now)) {
        await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
          title: const Text('Choose a future meetup time'),
          content: const Text('The meetup time must be later than the current time.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ));
        return;
      }
    }

    // The member-preferences endpoint requires at least 2 activity tags.
    // Validate here so Review Trip never submits an invalid payload.
    if (_step == 3 && _cats.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least 2 activity tags.'),
        ),
      );
      return;
    }

    if (_step == 1 && _createdTrip == null) {
      setState(() => _submitting = true);

      try {
        final dto = CreateTripDto(
          code: _code,
          title: _name.text.trim().isEmpty
              ? 'New Taralets Trip'
              : _name.text.trim(),
          description: _desc.text.trim(),
          date: _date ?? manilaWallNow(),
          durationDays: _durationDays,
          meetupTime: _meetupTime,
          wrapUpTime: _wrapTime,
          meetupName: _selected,
          latitude: widget.initialLatitude ?? 14.5896,
          longitude: widget.initialLongitude ?? 120.9753,
          memberNames: _members.map((m) => m.name).toList(),
          preferences: const GroupPreferences(
            categories: [],
            budget: '₱0',
            desiredPlacesPerDay: null,
          ),
          sourceItineraryId: widget.sourceItineraryId,
        );

        final trip = await ref.read(tripRepositoryProvider).createTrip(dto);
        _createdTrip = trip;
        _createdTripId = trip.id;
        ref.invalidate(myTripsProvider);
        _startPollingMembers();
      } catch (e) {
        if (mounted) {
          final message = e is TripException
              ? e.message
              : "Couldn't create the trip. Please check the details and try again.";
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              icon: const Icon(Icons.event_busy_outlined, color: Colors.red),
              title: const Text('Date unavailable'),
              content: Text(message),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Choose another date'))],
            ),
          );
        }
        setState(() => _submitting = false);
        return;
      }
      setState(() => _submitting = false);
    }

    if (_step == 2) {
      _membersPollTimer?.cancel();
    }

    setState(() => _step++);
  }

  Future<void> _submit() async {
    if (_submitting || _createdTripId == null) return;
    setState(() => _submitting = true);

    try {
      final parsedBudget = _budgetRange.maxBudget;
      final activityTagsToSave = _cats
          .map((tag) => matchActivityCategoryOption(tag, _activityOptions))
          .whereType<String>()
          .toSet()
          .toList();

      // 1. I-save ang GROUP Preferences
      final groupPreferences = GroupPreferences(
        categories: [...activityTagsToSave, ..._dietary, ..._accessibility],
        budget: '₱${parsedBudget.toInt()}',
        desiredPlacesPerDay: null,
      );

      await ref
          .read(tripRepositoryProvider)
          .updateGroupPreferences(_createdTripId!, groupPreferences);

      // 2. FIX: I-save din ang INDIVIDUAL Preferences ng LEADER para hindi lumabas na "No saved preferences"
      final dietaryToSave = _dietary.isEmpty ? ['None'] : _dietary;
      await ref
          .read(profilePreferencesRepoProvider)
          .saveTripPreferences(
            tripId: _createdTripId!,
            activityTags: activityTagsToSave,
            dietaryPreferences: dietaryToSave,
            maxBudget: parsedBudget,
            desiredPlacesPerDay: null,
            accessibilityPreferences: _accessibility,
          );

      if (mounted) {
        final trip = await ref
            .read(tripRepositoryProvider)
            .getTrip(_createdTripId!);
        ref.invalidate(myTripsProvider);
        if (mounted) {
          context.go(
            AppRoutes.tripLobby,
            extra: {'trip': trip, 'showCreatedOverlay': true},
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Couldn't save final preferences. Try again."),
          ),
        );
      }
    }
  }

  Future<void> _pickDate() async {
    final now = manilaWallNow();
    final today = DateTime(now.year, now.month, now.day);
    final d = await showDatePicker(
      context: context,
      initialDate: _date != null && !_date!.isBefore(today) ? _date! : today,
      firstDate: today,
      lastDate: DateTime(now.year + 3),
      builder: _pickerTheme,
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _pickTime(bool meetup) async {
    final t = await showTimePicker(
      context: context,
      initialTime: meetup ? _meetupTime : _wrapTime,
      builder: _pickerTheme,
    );
    if (t != null) setState(() => meetup ? _meetupTime = t : _wrapTime = t);
  }

  Widget _pickerTheme(BuildContext c, Widget? child) => Theme(
    data: Theme.of(c).copyWith(
      colorScheme: Theme.of(c).colorScheme.copyWith(primary: AppColors.orange),
    ),
    child: child!,
  );

  Widget _buildHeader() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            BackButtonTile(onTap: _back),
            const SizedBox(width: 12),
            Text(
              _titles[_step - 1],
              style: AppText.ui(18, FontWeight.w800, color: AppColors.navy),
            ),
          ],
        ),
        const SizedBox(height: 20),
        StepBar(
          current: _step + 1,
          labels: const ['Location', 'Details', 'Invite', 'Prefs', 'Review'],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final button = switch (_step) {
      1 => TaraletsButton.orange(
        label: 'Continue →',
        isLoading: _submitting,
        onPressed: _next,
      ),
      2 => TaraletsButton.orange(
        label: 'Continue to Preferences →',
        onPressed: _next,
      ),
      3 => TaraletsButton.orange(
        label: 'Confirm Preferences →',
        onPressed: _next,
      ),
      _ => TaraletsButton.orange(
        label: 'Create Trip 🎉',
        isLoading: _submitting,
        onPressed: _submit,
      ),
    };
    final body = switch (_step) {
      1 => _step1(),
      2 => _step3(),
      3 => _step4(),
      _ => _step5(),
    };

    return PopScope(
      canPop: _step == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(),
                const SizedBox(height: 20),
                ...body,
                button,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _timeBox(
    String label,
    TimeOfDay t,
    bool meetup, {
    required bool wrap,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.ui(13, FontWeight.w600)),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: () => _pickTime(meetup),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
              decoration: BoxDecoration(
                color: wrap ? AppColors.orangeSoft : AppColors.bg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: wrap
                      ? AppColors.orange.withValues(alpha: 0.25)
                      : AppColors.border,
                  width: 1.5,
                ),
              ),
              child: Text(
                formatTimeOfDay(t),
                style: AppText.mono(
                  13,
                  FontWeight.w400,
                  color: wrap ? AppColors.orange : AppColors.text,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _step1() {
    return [
      Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 6,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              "Let's plan your trip",
              style: AppText.ui(15, FontWeight.w800, color: AppColors.navy),
            ),
            const SizedBox(height: 16),
            TaraletsField(
              label: 'Trip Name',
              hint: 'My Gala',
              controller: _name,
            ),
            const SizedBox(height: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Date', style: AppText.ui(13, FontWeight.w600)),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: _pickDate,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border, width: 1.5),
                    ),
                    child: Text(
                      _date == null ? 'Select Date' : formatInputDate(_date!),
                      style: AppText.ui(
                        14,
                        FontWeight.w400,
                        color: _date == null
                            ? AppColors.placeholder
                            : AppColors.text,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.orangeSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.orange.withValues(alpha: 0.22),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.date_range_rounded, color: AppColors.orange),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tour duration',
                          style: AppText.ui(
                            13,
                            FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                        Text(
                          '${_durationDays} ${_durationDays == 1 ? 'day' : 'days'}${_date == null ? '' : ' · through ${formatInputDate(_date!.add(Duration(days: _durationDays - 1)))}'}',
                          style: AppText.ui(
                            11,
                            FontWeight.w500,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fewer days',
                    onPressed: _durationDays <= 1
                        ? null
                        : () => setState(() => _durationDays--),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text(
                    '$_durationDays',
                    style: AppText.ui(
                      15,
                      FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  IconButton(
                    tooltip: 'More days',
                    onPressed: _durationDays >= 30
                        ? null
                        : () => setState(() => _durationDays++),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _timeBox('Meetup Time', _meetupTime, true, wrap: false),
                const SizedBox(width: 10),
                _timeBox('Wrap-Up Time', _wrapTime, false, wrap: true),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.navy,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  AppIcons.calendar(
                    color: Colors.white.withValues(alpha: 0.6),
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Trip window: ${formatTimeOfDay(_meetupTime)} — ${formatTimeOfDay(_wrapTime)}',
                      style: AppText.ui(
                        12,
                        FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Taralets! will calculate each member's leave-by time and build time blocks around your schedule.",
              style: AppText.ui(12, FontWeight.w400, color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            TaraletsField(
              label: 'Description (optional)',
              hint: 'Weekend trip details...',
              controller: _desc,
              height: 70,
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _step3() {
    final joined = _members.where((m) => m.joined).length;
    final currentCode = _createdTrip?.code ?? _code;

    return [
      Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 6,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text("Who's joining you?", style: AppText.ui(13, FontWeight.w700)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(
                    'ROOM CODE',
                    style: AppText.ui(
                      11,
                      FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    currentCode,
                    style: AppText.mono(
                      30,
                      FontWeight.w900,
                      color: AppColors.navy,
                      letterSpacing: 2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TaraletsButton.ghost(
                    label: 'Copy Code',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: currentCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Code copied')),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TaraletsButton.orange(
                    label: 'Share Invite',
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(
                          text:
                              'Join my Taralets trip with room code $currentCode',
                        ),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Invite message copied')),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 6,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: TaraletsField(
                hint: 'Invite a friend by email or name...',
                controller: _username,
                radius: 10,
                fontSize: 13,
                verticalPadding: 12,
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () async {
                final n = _username.text.trim();

                if (n.isEmpty) return;

                if (_createdTripId == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Create the trip first before adding members.',
                      ),
                    ),
                  );
                  return;
                }

                try {
                  await ref
                      .read(tripRepositoryProvider)
                      .inviteMember(_createdTripId!, n);

                  if (!mounted) return;

                  setState(() {
                    _members.add(
                      _Member(
                        n[0].toUpperCase() + n.substring(1),
                        'Member',
                        false,
                      ),
                    );
                    _username.clear();
                  });

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('$n was added to the trip.')),
                  );
                } catch (e) {
                  if (!mounted) return;

                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text('Unable to add $n.')));
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Add',
                  style: AppText.ui(13, FontWeight.w700, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
      Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 6,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Trip Members', style: AppText.ui(13, FontWeight.w700)),
                Text(
                  '$joined/${_members.length} joined',
                  style: AppText.ui(
                    12,
                    FontWeight.w700,
                    color: AppColors.orange,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final m in _members) ...[
              Row(
                children: [
                  Avatar(name: m.name, size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.name, style: AppText.ui(14, FontWeight.w700)),
                        const SizedBox(height: 1),
                        Text(
                          m.role,
                          style: AppText.ui(
                            11,
                            FontWeight.w400,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: m.joined
                          ? AppColors.greenSoft
                          : AppColors.amberSoft,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      m.joined ? 'Joined' : 'Pending',
                      style: AppText.ui(
                        11,
                        FontWeight.w700,
                        color: m.joined
                            ? AppColors.greenText
                            : AppColors.amberText,
                      ),
                    ),
                  ),
                ],
              ),
              if (m != _members.last) const SizedBox(height: 10),
            ],
            if (_members.isEmpty)
              Text(
                "Share the code to start adding members.",
                style: AppText.ui(13, FontWeight.w400, color: AppColors.muted),
              ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _step4() {
    return [
      Text('What do you want to do?', style: AppText.ui(15, FontWeight.w700)),
      const SizedBox(height: 4),
      Text(
        "Modify your choices for this specific trip without altering your profile defaults.",
        style: AppText.ui(13, FontWeight.w400, color: AppColors.muted),
      ),
      const SizedBox(height: 14),

      _SectionCard(
        emoji: '🎯',
        title: 'What do you enjoy?',
        subtitle: 'Select at least 2 interests for this specific trip.',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _activityOptions
              .map(
                (tag) => _SelectChip(
                  emoji: _activityEmoji[tag],
                  label: tag,
                  selected: _cats.contains(tag),
                  onTap: () => setState(() {
                    if (_cats.contains(tag)) {
                      _cats.remove(tag);
                    } else {
                      _cats.add(tag);
                    }
                  }),
                ),
              )
              .toList(),
        ),
      ),
      const SizedBox(height: 16),

      _SectionCard(
        emoji: '🍽️',
        title: 'Dietary & dining',
        subtitle: 'Set dining restrictions for this trip.',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _dietaryOptions
              .map(
                (d) => _SelectChip(
                  emoji: _dietaryEmoji[d],
                  label: d,
                  selected: _dietary.contains(d),
                  onTap: () => setState(() {
                    if (_dietary.contains(d)) {
                      _dietary.remove(d);
                    } else if (d == 'None') {
                      _dietary.clear();
                      _dietary.add('None');
                    } else {
                      _dietary.remove('None');
                      _dietary.add(d);
                    }
                  }),
                ),
              )
              .toList(),
        ),
      ),
      const SizedBox(height: 16),

      _SectionCard(
        emoji: '💰',
        title: 'Spending budget',
        subtitle:
            'Choose your total budget range per person. The range maximum is used as the cap.',
        child: DropdownButtonFormField<TripBudgetRange>(
          value: _budgetRange,
          decoration: const InputDecoration(
            labelText: 'Budget range per person',
            prefixIcon: Icon(Icons.account_balance_wallet_outlined),
            border: OutlineInputBorder(),
          ),
          items: tripBudgetRanges
              .map(
                (range) =>
                    DropdownMenuItem(value: range, child: Text(range.label)),
              )
              .toList(),
          onChanged: (range) {
            if (range != null) setState(() => _budgetRange = range);
          },
        ),
      ),
      const SizedBox(height: 16),

      _SectionCard(
        emoji: '♿',
        title: 'Accessibility',
        subtitle: 'Any specific accessibility needs?',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _accessibilityOptions
              .map(
                (a) => _SelectChip(
                  label: a,
                  selected: _accessibility.contains(a),
                  onTap: () => setState(() {
                    if (_accessibility.contains(a)) {
                      _accessibility.remove(a);
                    } else {
                      _accessibility.add(a);
                    }
                  }),
                ),
              )
              .toList(),
        ),
      ),
    ];
  }

  List<Widget> _step5() {
    final title = _name.text.trim().isEmpty
        ? 'New Taralets Trip'
        : _name.text.trim();
    final rows = [
      ('📍', 'Meetup', _selected),
      (
        '📅',
        'Tour duration',
        '$_durationDays ${_durationDays == 1 ? 'day' : 'days'}',
      ),
      ('⏰', 'Target Arrival', formatTimeOfDay(_meetupTime)),
      ('👥', 'Members', '${_members.length} people'),
    ];

    final parsedBudget = _budgetRange.maxBudget;

    final combinedPrefs = [
      ..._cats,
      ..._dietary,
      _budgetRange.label,
      ..._accessibility,
    ];

    return [
      Container(
        margin: const EdgeInsets.only(bottom: 16),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 6,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: AppColors.navy,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppText.ui(18, FontWeight.w800, color: Colors.white),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatLongDate(_date ?? DateTime.now()),
                    style: AppText.ui(
                      13,
                      FontWeight.w400,
                      color: Colors.white.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final r in rows) ...[
                    Row(
                      children: [
                        Text(r.$1, style: const TextStyle(fontSize: 20)),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.$2,
                              style: AppText.ui(
                                11,
                                FontWeight.w400,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(r.$3, style: AppText.ui(14, FontWeight.w700)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                  Text(
                    'PREFERENCES',
                    style: AppText.ui(
                      11,
                      FontWeight.w400,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (combinedPrefs.isEmpty)
                    Text(
                      'No specific preferences selected.',
                      style: AppText.ui(
                        12,
                        FontWeight.w400,
                        color: AppColors.muted,
                      ),
                    )
                  else
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in combinedPrefs)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.orangeSoft,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              t,
                              style: AppText.ui(
                                12,
                                FontWeight.w600,
                                color: AppColors.orange,
                              ),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final m in _members)
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Avatar(name: m.name, size: 34),
                            const SizedBox(height: 3),
                            Text(
                              m.name,
                              style: AppText.ui(
                                9,
                                FontWeight.w600,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ];
  }
}

class _Pressable extends StatefulWidget {
  const _Pressable({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.95 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  final String emoji;
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.orangeSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(emoji, style: const TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppText.ui(
                        16,
                        FontWeight.w900,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: AppText.ui(
                        12,
                        FontWeight.w400,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
          const SizedBox(height: 18),
          child,
        ],
      ),
    );
  }
}

class _SelectChip extends StatelessWidget {
  const _SelectChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.emoji,
  });

  final String label;
  final String? emoji;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.orange : AppColors.bg,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: selected ? AppColors.orange : AppColors.border,
            width: 1.5,
          ),
          boxShadow: selected
              ? const [
                  BoxShadow(
                    color: AppColors.orangeSoft,
                    blurRadius: 10,
                    spreadRadius: 2,
                  ),
                ]
              : const [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (emoji != null) ...[
              Text(emoji!, style: const TextStyle(fontSize: 16)),
              const SizedBox(width: 6),
            ],
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 220),
              style: AppText.ui(
                13,
                FontWeight.w700,
                color: selected ? Colors.white : AppColors.navy,
              ),
              child: Text(label),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              child: selected
                  ? const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}
