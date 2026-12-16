import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../shared/widgets/auth_backdrop.dart';
import '../../../../shared/widgets/auth_logo.dart';
import '../../../../shared/widgets/fade_slide_in.dart';
import '../../../../shared/widgets/taralets_button.dart';
import '../../../../shared/widgets/taralets_text_field.dart'; // FIX: Idinagdag ang Custom TextField
import '../../data/profile_preferences_repository.dart';
import '../../../../repositories/repository_providers.dart';
import '../../../../repositories/trip_repository.dart';
import '../../../trip/data/budget_ranges.dart';

class MemberTripPreferencesScreen extends ConsumerStatefulWidget {
  final String? returnRoute;
  final Object? returnExtra;
  final String? tripId;

  const MemberTripPreferencesScreen({
    super.key,
    this.tripId,
    this.returnRoute,
    this.returnExtra,
  });

  @override
  ConsumerState<MemberTripPreferencesScreen> createState() =>
      _MemberTripPreferenceScreenState();
}

class _MemberTripPreferenceScreenState
    extends ConsumerState<MemberTripPreferencesScreen>
    with SingleTickerProviderStateMixin {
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

  final List<String> _selectedActivities = [];
  final List<String> _selectedDietary = [];
  final List<String> _selectedAccessibility = [];

  TripBudgetRange _budgetRange = tripBudgetRanges[2];

  bool _isLoading = false;
  bool _tagError = false;

  final GlobalKey _tagsKey = GlobalKey();
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadTripPreferences());
  }

  Future<void> _loadTripPreferences() async {
    if (widget.tripId == null) return;
    try {
      final preferences = await ref
          .read(profilePreferencesRepoProvider)
          .getTripPreferences(widget.tripId!);
      if (!mounted) return;
      final budget = (preferences['max_budget'] as num?)?.toDouble();
      setState(() {
        _selectedActivities
          ..clear()
          ..addAll(List<String>.from(preferences['activity_tags'] ?? const []));
        _selectedDietary
          ..clear()
          ..addAll(List<String>.from(preferences['dietary_preferences'] ?? const []));
        _selectedAccessibility
          ..clear()
          ..addAll(List<String>.from(preferences['accessibility_preferences'] ?? const []));
        if (budget != null) {
          _budgetRange = tripBudgetRanges.firstWhere(
            (range) => range.maxBudget == budget,
            orElse: () => tripBudgetRanges[2],
          );
        }
      });
    } catch (_) {
      // A member with no trip preferences starts with the existing blank form.
    }
  }

  Future<void> _savePreferences() async {
    if (_selectedActivities.length < 2) {
      setState(() => _tagError = true);
      HapticFeedback.mediumImpact();
      final ctx = _tagsKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutCubic,
          alignment: 0.1,
        );
      }
      _shake.forward(from: 0);
      await _toast('Please select at least 2 activity tags');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final dietaryToSave = _selectedDietary.isEmpty
          ? ['None']
          : _selectedDietary;

      if (widget.tripId == null) {
        await _toast('Trip information is missing');
        return;
      }

      final parsedBudget = _budgetRange.maxBudget;

      await ref
          .read(profilePreferencesRepoProvider)
          .saveTripPreferences(
            tripId: widget.tripId!,
            activityTags: _selectedActivities,
            dietaryPreferences: dietaryToSave,
            maxBudget: parsedBudget,
            desiredPlacesPerDay: null,
            accessibilityPreferences: _selectedAccessibility,
          );

      final trip = await ref
          .read(tripRepositoryProvider)
          .getTrip(widget.tripId!);

      // ITO ANG PAPALIT DOON SA LUMANG if (mounted) BLOCK:
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            icon: const Icon(Icons.check_circle_outline, color: Colors.green),
            title: const Text('Preferences saved'),
            content: const Text('Your preferences for this trip have been updated.'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Continue'))],
          ),
        );

        // Dumiretso na sa Trip Lobby at ipasa ang trip data
        context.pushReplacement(AppRoutes.tripLobby, extra: trip);
      }
    } on DioException catch (e) {
      await _toast(_errorText(e, 'Failed to save preferences'));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _errorText(DioException e, String fallback) {
    final data = e.response?.data;
    if (data is Map && data['detail'] != null) {
      final d = data['detail'];
      if (d is String) return d;
      if (d is List && d.isNotEmpty && d.first is Map) {
        return (d.first['msg'] ?? fallback).toString();
      }
    }
    if (e.type == DioExceptionType.connectionError) {
      return "Can't reach the server. Is the backend running?";
    }
    return fallback;
  }

  Future<void> _toast(String message, {bool isError = true}) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(isError ? Icons.error_outline : Icons.check_circle_outline,
            color: isError ? Colors.red.shade600 : Colors.green.shade600),
        title: Text(isError ? 'Please check this' : 'Completed'),
        content: Text(message),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
  }

  void _toggleActivity(String tag) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedActivities.contains(tag)) {
        _selectedActivities.remove(tag);
      } else {
        _selectedActivities.add(tag);
      }
      if (_selectedActivities.length >= 2) _tagError = false;
    });
  }

  void _toggleDietary(String tag) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedDietary.contains(tag)) {
        _selectedDietary.remove(tag);
      } else if (tag == 'None') {
        _selectedDietary
          ..clear()
          ..add('None');
      } else {
        _selectedDietary
          ..remove('None')
          ..add(tag);
      }
    });
  }

  double get _progress {
    var p = 0.0;
    p += 0.6 * (math.min(_selectedActivities.length, 2) / 2);
    if (_selectedDietary.isNotEmpty) p += 0.4;
    return p.clamp(0.0, 1.0).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      bottomNavigationBar: _buildBottomBar(),
      body: AuthBackdrop(
        child: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: AuthLogo(emoji: '🧭', size: 76)),
                    const SizedBox(height: 18),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 150),
                      child: Text(
                        'Travel Preferences',
                        textAlign: TextAlign.center,
                        style: AppText.ui(
                          26,
                          FontWeight.w900,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 250),
                      child: Text(
                        'Tell us what you like to explore and your dietary preferences.',
                        textAlign: TextAlign.center,
                        style: AppText.ui(
                          14,
                          FontWeight.w400,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 350),
                      child: _tagsSection(),
                    ),
                    const SizedBox(height: 16),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 450),
                      child: _dietarySection(),
                    ),
                    const SizedBox(height: 16),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 550),
                      child: _budgetSection(),
                    ),
                    const SizedBox(height: 16),
                    const SizedBox(height: 16),
                    FadeSlideIn(
                      delay: const Duration(milliseconds: 650),
                      child: _accessibilitySection(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 20,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  'Personalization',
                  style: AppText.ui(12, FontWeight.w700, color: AppColors.navy),
                ),
                const Spacer(),
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: _progress),
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => Text(
                    '${(v * 100).round()}%',
                    style: AppText.ui(
                      12,
                      FontWeight.w800,
                      color: AppColors.orange,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(end: _progress),
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: v,
                  minHeight: 8,
                  backgroundColor: AppColors.border,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColors.orange,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            TaraletsButton.orange(
              label: 'Save Preferences',
              isLoading: _isLoading,
              onPressed: _savePreferences,
            ),
          ],
        ),
      ),
    );
  }

  Widget _tagsSection() {
    final count = _selectedActivities.length;
    final ok = count >= 2;

    final Color badgeBg = ok
        ? Colors.green.shade50
        : (_tagError ? Colors.red.shade50 : AppColors.orangeSoft);
    final Color badgeFg = ok
        ? Colors.green.shade700
        : (_tagError ? Colors.red.shade700 : AppColors.orange);

    final badge = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: badgeBg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: ok
                ? Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Icon(
                      Icons.check_circle_rounded,
                      size: 14,
                      color: badgeFg,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          Text(
            '$count selected',
            style: AppText.ui(12, FontWeight.w800, color: badgeFg),
          ),
        ],
      ),
    );

    return AnimatedBuilder(
      key: _tagsKey,
      animation: _shake,
      builder: (context, child) {
        final t = _shake.value;
        final dx = math.sin(t * math.pi * 6) * 10 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: _SectionCard(
        emoji: '🎯',
        title: 'What do you enjoy?',
        subtitle:
            'Pick at least 2 interests. These will be your default activities for trips.',
        trailing: badge,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _activityOptions
              .map(
                (tag) => _SelectChip(
                  emoji: _activityEmoji[tag],
                  label: tag,
                  selected: _selectedActivities.contains(tag),
                  onTap: () => _toggleActivity(tag),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  Widget _dietarySection() {
    return _SectionCard(
      emoji: '🍽️',
      title: 'Dietary & dining',
      subtitle:
          'Set your default dining restrictions. You can still modify these per trip.',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _dietaryOptions
            .map(
              (tag) => _SelectChip(
                emoji: _dietaryEmoji[tag],
                label: tag,
                selected: _selectedDietary.contains(tag),
                onTap: () => _toggleDietary(tag),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _budgetSection() {
    return _SectionCard(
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
    );
  }

  Widget _accessibilitySection() {
    return _SectionCard(
      emoji: '♿',
      title: 'Accessibility',
      subtitle: 'Select any features that matter to you.',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _accessibilityOptions.map((option) {
          return _SelectChip(
            label: option,
            selected: _selectedAccessibility.contains(option),
            onTap: () {
              setState(() {
                if (_selectedAccessibility.contains(option)) {
                  _selectedAccessibility.remove(option);
                } else {
                  _selectedAccessibility.add(option);
                }
              });
            },
          );
        }).toList(),
      ),
    );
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
