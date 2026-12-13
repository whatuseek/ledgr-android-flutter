import 'dart:math' as math;

enum HubSolarPhase { day, dawn, evening, night }

enum SkyMoodId { sunrise, morning, afternoon, sunset, night }

class WorldCapitalHub {
  final String code;
  final String city;
  final String country;
  final double utcOffsetHours;
  final double lat;
  final double lon;
  final bool primary;

  const WorldCapitalHub({
    required this.code,
    required this.city,
    required this.country,
    required this.utcOffsetHours,
    required this.lat,
    required this.lon,
    this.primary = false,
  });
}

class WorldCapitalClock {
  final WorldCapitalHub hub;
  final String time24;
  final int hour;
  final bool isDaytime;
  final HubSolarPhase solarPhase;
  final double svgX;
  final double svgY;

  const WorldCapitalClock({
    required this.hub,
    required this.time24,
    required this.hour,
    required this.isDaytime,
    required this.solarPhase,
    required this.svgX,
    required this.svgY,
  });
}

class LocalSolarState {
  final SkyMoodId mood;
  final String moodLabel;
  final String greeting;
  final String dateLabel;
  final String timeLabel;
  final bool isDaytime;
  final double arcProgress;
  final String startLabel;
  final String endLabel;

  const LocalSolarState({
    required this.mood,
    required this.moodLabel,
    required this.greeting,
    required this.dateLabel,
    required this.timeLabel,
    required this.isDaytime,
    required this.arcProgress,
    required this.startLabel,
    required this.endLabel,
  });
}

class WorldTimeEngine {
  WorldTimeEngine._();

  static const List<WorldCapitalHub> capitalHubs = [
    WorldCapitalHub(
      code: 'USD',
      city: 'New York',
      country: 'United States',
      utcOffsetHours: -5,
      lat: 40.71,
      lon: -74.01,
    ),
    WorldCapitalHub(
      code: 'EUR',
      city: 'Paris',
      country: 'France',
      utcOffsetHours: 1,
      lat: 48.86,
      lon: 2.35,
    ),
    WorldCapitalHub(
      code: 'IND',
      city: 'New Delhi',
      country: 'India',
      utcOffsetHours: 5.5,
      lat: 28.61,
      lon: 77.21,
    ),
    WorldCapitalHub(
      code: 'THB',
      city: 'Bangkok',
      country: 'Thailand',
      utcOffsetHours: 7,
      lat: 13.76,
      lon: 100.5,
      primary: true,
    ),
    WorldCapitalHub(
      code: 'JPY',
      city: 'Tokyo',
      country: 'Japan',
      utcOffsetHours: 9,
      lat: 35.68,
      lon: 139.69,
    ),
  ];

  static const List<WorldCapitalHub> atlasHubs = [
    WorldCapitalHub(code: 'CAD', city: 'Vancouver', country: 'Canada', utcOffsetHours: -8, lat: 49.28, lon: -123.12),
    WorldCapitalHub(code: 'USD', city: 'New York', country: 'United States', utcOffsetHours: -5, lat: 40.71, lon: -74.01, primary: true),
    WorldCapitalHub(code: 'BRL', city: 'Sao Paulo', country: 'Brazil', utcOffsetHours: -3, lat: -23.55, lon: -46.63),
    WorldCapitalHub(code: 'GBP', city: 'London', country: 'United Kingdom', utcOffsetHours: 0, lat: 51.51, lon: -0.13),
    WorldCapitalHub(code: 'EUR', city: 'Paris', country: 'France', utcOffsetHours: 1, lat: 48.86, lon: 2.35),
    WorldCapitalHub(code: 'AED', city: 'Dubai', country: 'UAE', utcOffsetHours: 4, lat: 25.2, lon: 55.27),
    WorldCapitalHub(code: 'IND', city: 'New Delhi', country: 'India', utcOffsetHours: 5.5, lat: 28.61, lon: 77.21),
    WorldCapitalHub(code: 'THB', city: 'Bangkok', country: 'Thailand', utcOffsetHours: 7, lat: 13.76, lon: 100.5, primary: true),
    WorldCapitalHub(code: 'SGD', city: 'Singapore', country: 'Singapore', utcOffsetHours: 8, lat: 1.35, lon: 103.82),
    WorldCapitalHub(code: 'JPY', city: 'Tokyo', country: 'Japan', utcOffsetHours: 9, lat: 35.68, lon: 139.69),
    WorldCapitalHub(code: 'AUD', city: 'Sydney', country: 'Australia', utcOffsetHours: 11, lat: -33.87, lon: 151.21),
    WorldCapitalHub(code: 'NZD', city: 'Auckland', country: 'New Zealand', utcOffsetHours: 13, lat: -36.85, lon: 174.76),
  ];

  static ({double x, double y}) projectLatLon(double lat, double lon) {
    return (
      x: ((lon + 180.0) / 360.0) * 1000.0,
      y: ((90.0 - lat) / 180.0) * 500.0,
    );
  }

  static ({double subsolarLatDeg, double subsolarLonDeg}) computeSolarPosition(DateTime now) {
    final utc = now.toUtc();
    final startOfYear = DateTime.utc(utc.year, 1, 1);
    final dayOfYear = utc.difference(startOfYear).inDays + 1;
    final decDeg = -23.44 * math.cos((2 * math.pi / 365.0) * (dayOfYear + 10));
    final utcHours = utc.hour + utc.minute / 60.0 + utc.second / 3600.0;
    var subLon = (12.0 - utcHours) * 15.0;
    while (subLon > 180) subLon -= 360;
    while (subLon < -180) subLon += 360;
    return (subsolarLatDeg: decDeg, subsolarLonDeg: subLon);
  }

  static List<WorldCapitalClock> buildHubClocks(
    DateTime now, {
    List<WorldCapitalHub> hubs = capitalHubs,
  }) {
    final utc = now.toUtc();
    return hubs.map((h) {
      final offsetMinutes = (h.utcOffsetHours * 60).round();
      final local = utc.add(Duration(minutes: offsetMinutes));
      final hour = local.hour;
      final minute = local.minute;
      final time24 = '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

      HubSolarPhase phase;
      if (hour >= 5 && hour < 8) {
        phase = HubSolarPhase.dawn;
      } else if (hour >= 8 && hour < 17) {
        phase = HubSolarPhase.day;
      } else if (hour >= 17 && hour < 20) {
        phase = HubSolarPhase.evening;
      } else {
        phase = HubSolarPhase.night;
      }

      final pt = projectLatLon(h.lat, h.lon);
      return WorldCapitalClock(
        hub: h,
        time24: time24,
        hour: hour,
        isDaytime: hour >= 6 && hour < 18,
        solarPhase: phase,
        svgX: pt.x,
        svgY: pt.y,
      );
    }).toList();
  }

  static LocalSolarState computeLocalSolarState(DateTime now) {
    final h = now.hour;
    final m = now.minute;
    final s = now.second;
    final totalHours = h + m / 60.0 + s / 3600.0;

    final SkyMoodId mood;
    final String moodLabel;
    final String greeting;

    if (h >= 5 && h < 8) {
      mood = SkyMoodId.sunrise;
      moodLabel = 'Dawn Horizon';
      greeting = 'Good Morning';
    } else if (h >= 8 && h < 12) {
      mood = SkyMoodId.morning;
      moodLabel = 'Morning Session';
      greeting = 'Good Morning';
    } else if (h >= 12 && h < 17) {
      mood = SkyMoodId.afternoon;
      moodLabel = 'Midday Markets';
      greeting = 'Good Afternoon';
    } else if (h >= 17 && h < 20) {
      mood = SkyMoodId.sunset;
      moodLabel = 'Dusk Close';
      greeting = 'Good Evening';
    } else {
      mood = SkyMoodId.night;
      moodLabel = 'Night Watch';
      greeting = 'Good Evening';
    }

    final isDay = totalHours >= 6.0 && totalHours < 18.0;
    final double arcProgress;
    if (isDay) {
      arcProgress = ((totalHours - 6.0) / 12.0).clamp(0.0, 1.0);
    } else {
      final nightHour = totalHours >= 18.0 ? totalHours - 18.0 : totalHours + 6.0;
      arcProgress = (nightHour / 12.0).clamp(0.0, 1.0);
    }

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final dateLabel = '${weekdays[now.weekday - 1]}, ${now.day} ${months[now.month - 1]} ${now.year}';
    final timeLabel =
        '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';

    return LocalSolarState(
      mood: mood,
      moodLabel: moodLabel,
      greeting: greeting,
      dateLabel: dateLabel,
      timeLabel: timeLabel,
      isDaytime: isDay,
      arcProgress: arcProgress,
      startLabel: isDay ? '06:00' : '18:00',
      endLabel: isDay ? '18:00' : '06:00',
    );
  }
}
