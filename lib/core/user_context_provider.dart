import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum UserStressLevel { low, medium, high }

enum TimePeriod { night, earlyMorning, morning, afternoon, evening }

class UserContext {
  final UserStressLevel stressLevel;
  final Brightness ambientBrightness;
  final DateTime currentTime;
  final TimePeriod timePeriod;
  final double motionIntensity;

  UserContext({
    required this.stressLevel,
    required this.ambientBrightness,
    required this.currentTime,
    required this.timePeriod,
    required this.motionIntensity,
  });

  UserContext copyWith({
    UserStressLevel? stressLevel,
    Brightness? ambientBrightness,
    DateTime? currentTime,
    TimePeriod? timePeriod,
    double? motionIntensity,
  }) {
    return UserContext(
      stressLevel: stressLevel ?? this.stressLevel,
      ambientBrightness: ambientBrightness ?? this.ambientBrightness,
      currentTime: currentTime ?? this.currentTime,
      timePeriod: timePeriod ?? this.timePeriod,
      motionIntensity: motionIntensity ?? this.motionIntensity,
    );
  }

  /// Calculate time-based intensity factor for animations (0-1)
  /// Higher in morning, lower at night
  double get timeIntensityFactor {
    switch (timePeriod) {
      case TimePeriod.night:
        return 0.4;
      case TimePeriod.earlyMorning:
        return 0.6;
      case TimePeriod.morning:
        return 0.9;
      case TimePeriod.afternoon:
        return 1.0;
      case TimePeriod.evening:
        return 0.75;
    }
  }

  /// Is user in high-activity/rush hours
  bool get isRushHour {
    final hour = currentTime.hour;
    return (hour >= 7 && hour < 9) || (hour >= 17 && hour < 19);
  }
}

class UserContextNotifier extends StateNotifier<UserContext>
    with WidgetsBindingObserver {
  UserContextNotifier()
      : super(UserContext(
          stressLevel: UserStressLevel.low,
          ambientBrightness:
              WidgetsBinding.instance.platformDispatcher.platformBrightness,
          currentTime: DateTime.now(),
          timePeriod: _calculateTimePeriod(DateTime.now()),
          motionIntensity: 0.0,
        )) {
    WidgetsBinding.instance.addObserver(this);
    _scheduleHourlyUpdate();
  }

  late Timer _timer;

  /// Everything derived from the time only changes on the hour.
  void _scheduleHourlyUpdate() {
    final DateTime now = DateTime.now();
    final DateTime nextHour =
        DateTime(now.year, now.month, now.day, now.hour + 1);
    _timer = Timer(nextHour.difference(now), () {
      final DateTime time = DateTime.now();
      state = state.copyWith(
        currentTime: time,
        timePeriod: _calculateTimePeriod(time),
      );
      _scheduleHourlyUpdate();
    });
  }

  static TimePeriod _calculateTimePeriod(DateTime time) {
    final hour = time.hour;
    if (hour >= 0 && hour < 5) {
      return TimePeriod.night;
    } else if (hour >= 5 && hour < 7) {
      return TimePeriod.earlyMorning;
    } else if (hour >= 7 && hour < 12) {
      return TimePeriod.morning;
    } else if (hour >= 12 && hour < 17) {
      return TimePeriod.afternoon;
    } else {
      return TimePeriod.evening;
    }
  }

  @override
  void didChangePlatformBrightness() {
    final brightness =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    if (brightness != state.ambientBrightness) {
      state = state.copyWith(ambientBrightness: brightness);
    }
  }

  void updateAmbientBrightness(Brightness brightness) {
    if (brightness != state.ambientBrightness) {
      state = state.copyWith(ambientBrightness: brightness);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer.cancel();
    super.dispose();
  }
}

final userContextProvider =
    StateNotifierProvider<UserContextNotifier, UserContext>((ref) {
  return UserContextNotifier();
});
