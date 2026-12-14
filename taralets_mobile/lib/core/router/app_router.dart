import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/auth/presentation/screens/otp_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';

import '../../features/discover/presentation/screens/discover_screen.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/itinerary/data/models/itinerary_models.dart';
import '../../features/itinerary/presentation/controllers/itinerary_draft_controller.dart';
import '../../features/itinerary/presentation/screens/itinerary_screen.dart';
import '../../features/itinerary/presentation/screens/selected_places_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';
import '../../features/profile/presentation/screens/friends_screen.dart';
import '../../features/profile/presentation/screens/preference_screen.dart';
import '../../features/profile/presentation/screens/member_trip_preferences_screen.dart';
import '../../features/trip/presentation/screens/create_trip_screen.dart';
import '../../features/trip/presentation/screens/group_prefs_screen.dart';
import '../../features/trip/presentation/screens/group_recommendations_screen.dart';
import '../../features/trip/presentation/screens/join_trip_screen.dart';
import '../../features/trip/presentation/screens/my_trips_screen.dart';
import '../../features/trip/presentation/screens/trip_created_screen.dart';
import '../../features/trip/presentation/screens/trip_lobby_screen.dart';
import '../../features/trip/presentation/screens/active_trip_screen.dart';
import '../../features/trip/presentation/screens/edit_trip_screen.dart';
import '../../features/trip/presentation/screens/trip_start_screen.dart';
import '../../features/trip/presentation/screens/friends_trips_screen.dart';
import '../../features/routing/presentation/screens/commute_planner_screen.dart';
import '../../features/routing/presentation/screens/group_commute_planner_screen.dart';
import '../../features/auth/presentation/screens/forgot_password_screen.dart';
import '../../features/auth/presentation/screens/reset_password_screen.dart';
import '../../repositories/trip_repository.dart';
import 'app_routes.dart';
import 'app_shell.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Soft fade + slight upward slide, used for the splash and auth screens.
CustomTransitionPage<void> _fadeSlide(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 420),
    reverseTransitionDuration: const Duration(milliseconds: 300),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurveTween(curve: Curves.easeOutCubic).animate(animation);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: AppRoutes.splash,
    routes: [
      // Splash: full screen, no bottom bar.
      GoRoute(
        path: AppRoutes.splash,
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _fadeSlide(state, const SplashScreen()),
      ),

      GoRoute(
        path: AppRoutes.preferences,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const PreferenceScreen(),
      ),

      GoRoute(
        path: AppRoutes.tripPreferences,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final extra = state.extra;

          if (extra is Map<String, dynamic>) {
            return MemberTripPreferencesScreen(
              tripId: extra['tripId'] as String?,
              returnRoute: extra['returnRoute'] as String?,
              returnExtra: extra['returnExtra'],
            );
          }

          return const MemberTripPreferencesScreen();
        },
      ),
      // Main app: bottom navigation (Home, Discover, Trips, Itinerary, Profile).
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.discover,
                builder: (context, state) => const DiscoverScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.trips,
                builder: (context, state) => const MyTripsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.itinerary,
                builder: (context, state) {
                  final extra = state.extra;
                  return ItineraryScreen(
                    initialPlan: extra is ItineraryPlan ? extra : null,
                    tripId: extra is Map ? extra['tripId'] as String? : null,
                  );
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),

      GoRoute(
        path: AppRoutes.friends,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const FriendsScreen(),
      ),

      // Auth routes: full screen, no bottom bar.
      GoRoute(
        path: AppRoutes.login,
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _fadeSlide(state, const LoginScreen()),
      ),
      GoRoute(
        path: AppRoutes.register,
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _fadeSlide(state, const RegisterScreen()),
      ),
      GoRoute(
        path: AppRoutes.otp,
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          // The email is passed from Register/Login through `extra`.
          final email = state.extra as String? ?? '';
          return _fadeSlide(state, OtpScreen(email: email));
        },
      ),

      // Full-screen, no bottom bar (matches Figma: hasNav is false for join-trip).
      GoRoute(
        path: AppRoutes.joinTrip,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const JoinTripScreen(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      // Idinagdag: Reset Password
      GoRoute(
        path: AppRoutes.resetPassword,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final email = state.extra as String? ?? '';
          return ResetPasswordScreen(email: email);
        },
      ),
      GoRoute(
        path: AppRoutes.tripStart,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const TripStartScreen(),
      ),
      GoRoute(
        path: AppRoutes.friendsTrips,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          return const FriendsTripsScreen();
        },
      ),
      GoRoute(
        path: AppRoutes.createTrip,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>? ?? const {};
          return CreateTripScreen(
            initialLocationName: extra['locationName']?.toString(),
            initialLatitude: (extra['latitude'] as num?)?.toDouble(),
            initialLongitude: (extra['longitude'] as num?)?.toDouble(),
            sourceItineraryId: extra['sourceItineraryId']?.toString(),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.tripCreated,
        parentNavigatorKey: _rootNavigatorKey,
        // If the app was restarted on this route there is no trip to show.
        redirect: (context, state) =>
            state.extra is Trip ? null : AppRoutes.home,
        builder: (context, state) =>
            TripCreatedScreen(trip: state.extra! as Trip),
      ),

      // Group Lobby: Full screen bago umalis ang grupo
      GoRoute(
        path: AppRoutes.tripLobby,
        parentNavigatorKey: _rootNavigatorKey,
        redirect: (context, state) {
          if (state.extra is Trip) return null;
          if (state.extra is Map<String, dynamic> &&
              (state.extra as Map)['trip'] is Trip) {
            return null;
          }
          return AppRoutes.trips;
        },
        builder: (context, state) {
          if (state.extra is Map<String, dynamic>) {
            final data = state.extra as Map<String, dynamic>;
            return TripLobbyScreen(
              trip: data['trip'] as Trip,
              showCreatedOverlay: data['showCreatedOverlay'] as bool? ?? false,
            );
          }
          return TripLobbyScreen(trip: state.extra! as Trip);
        },
      ),

      // Edit Trip: Leader-only form (pops with updated Trip)
      GoRoute(
        path: AppRoutes.editTrip,
        parentNavigatorKey: _rootNavigatorKey,
        redirect: (context, state) =>
            state.extra is Trip ? null : AppRoutes.trips,
        builder: (context, state) => EditTripScreen(trip: state.extra! as Trip),
      ),

      // Active Trip: Live on-the-way group tracker & schedule
      GoRoute(
        path: AppRoutes.activeTrip,
        parentNavigatorKey: _rootNavigatorKey,
        redirect: (context, state) =>
            state.extra is Trip ? null : AppRoutes.trips,
        builder: (context, state) =>
            ActiveTripScreen(trip: state.extra! as Trip),
      ),
      GoRoute(
        path: AppRoutes.groupPrefs,
        parentNavigatorKey: _rootNavigatorKey,
        redirect: (context, state) =>
            state.extra is Trip ? null : AppRoutes.trips,
        builder: (context, state) =>
            GroupPrefsScreen(trip: state.extra! as Trip),
      ),
      GoRoute(
        path: AppRoutes.lobbyItinerary,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final extra = state.extra;
          return ItineraryScreen(
            initialPlan: extra is ItineraryPlan ? extra : null,
            tripId: extra is Map ? extra['tripId'] as String? : null,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.recommendations, // Gamitin ang variable mo
        builder: (context, state) {
          final extra = state.extra;
          final groupId = extra is Map ? extra['groupId'] as String? ?? '' : '';

          return GroupRecommendationsScreen(groupId: groupId);
        },
      ),
      GoRoute(
        path: AppRoutes.selectedPlaces,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final extra = state.extra;
          final draft = extra is ItineraryDraftController
              ? extra
              : extra is Map
              ? extra['draft'] as ItineraryDraftController?
              : null;
          final tripId = extra is Map
              ? extra['tripId'] as String?
              : draft?.tripId;
          return SelectedPlacesScreen(draft: draft, tripId: tripId);
        },
      ),
      GoRoute(
        path: AppRoutes.commutePlanner,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => CommutePlannerScreen(
          initialTrip: state.extra is Map<String, dynamic>
              ? state.extra as Map<String, dynamic>
              : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.groupCommutePlanner,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => GroupCommutePlannerScreen(
          trip: state.extra is Map<String, dynamic>
              ? state.extra as Map<String, dynamic>
              : const {},
        ),
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});
