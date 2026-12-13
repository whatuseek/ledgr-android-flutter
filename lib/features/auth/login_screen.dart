import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import '../../core/models/erp_models.dart';
import '../../core/time/world_time.dart';
import '../../data/repositories/erp_repository.dart';
import 'flat_atlas_world_map.dart';
import 'live_solar_clock_card.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _pinController = TextEditingController();
  UserRole _role = UserRole.admin;
  String? _error;
  late DateTime _now;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _pinController.dispose();
    super.dispose();
  }

  void _attemptLogin([String? overridePin, UserRole? overrideRole]) {
    final role = overrideRole ?? _role;
    final pin = overridePin ?? _pinController.text;
    final ok = ref.read(erpControllerProvider.notifier).loginWithPin(role, pin);
    if (!ok) {
      setState(() => _error = 'Invalid PIN for ${role.name.toUpperCase()}.');
    } else {
      setState(() => _error = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(erpControllerProvider);
    final isDark = appState.db.settings.isDark;
    final solar = WorldTimeEngine.computeLocalSolarState(_now);
    final capitals = WorldTimeEngine.buildHubClocks(_now);
    final atlasHubs = WorldTimeEngine.buildHubClocks(_now, hubs: WorldTimeEngine.atlasHubs);
    final size = MediaQuery.sizeOf(context);
    final isWide = size.width >= 768;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: LedgRBackdrop(
        child: Stack(
          children: [
            // Full-bleed non-interactive FlatAtlasWorldMap ambient layer
            Positioned.fill(
              child: SafeArea(
                child: IgnorePointer(
                  child: Opacity(
                    opacity: isDark ? 0.55 : 0.75,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 40, bottom: 20),
                      child: FlatAtlasWorldMap(
                        now: _now,
                        isDark: isDark,
                        hubs: atlasHubs,
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Top safe bar with theme switcher & pending cloud indicator
            Positioned.fill(
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.only(
                      left: 16,
                      right: 16,
                      top: 12,
                      bottom: 24 + MediaQuery.viewInsetsOf(context).bottom * 0.25,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: isWide ? 880 : 440),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: (isDark ? LedgRColors.darkSurface : LedgRColors.lightSurface),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: (isDark ? LedgRColors.darkBorder : LedgRColors.lightBorder),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.verified_user_rounded,
                                      size: 14,
                                      color: LedgRColors.cobalt,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      appState.db.settings.companyName,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Spacer(),
                              if (appState.preLoginPendingFromPeer)
                                Container(
                                  margin: const EdgeInsets.only(right: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: LedgRColors.cobalt.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: LedgRColors.cobalt),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.cloud_download_rounded,
                                          size: 14, color: LedgRColors.cobalt),
                                      SizedBox(width: 4),
                                      Text(
                                        'Sync Ready',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: LedgRColors.cobalt,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              IconButton.filledTonal(
                                onPressed: () =>
                                    ref.read(erpControllerProvider.notifier).toggleTheme(),
                                icon: Icon(
                                  isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          if (isWide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: LiveSolarClockCard(
                                    solar: solar,
                                    capitals: capitals,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(child: _buildLoginCard(context, appState)),
                              ],
                            )
                          else ...[
                            LiveSolarClockCard(solar: solar, capitals: capitals),
                            const SizedBox(height: 14),
                            _buildLoginCard(context, appState),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoginCard(BuildContext context, ErpAppState appState) {
    return LedgRGlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF2563EB), Color(0xFF1E40AF)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Text(
                  'L',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 22,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LedgR ERP Vault',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 18),
                    ),
                    Text(
                      'SQLite Offline Engine · AES-256 Cloud Sync',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SegmentedButton<UserRole>(
            segments: const [
              ButtonSegment(
                value: UserRole.admin,
                label: Text('Admin'),
                icon: Icon(Icons.admin_panel_settings_rounded, size: 17),
              ),
              ButtonSegment(
                value: UserRole.viewer,
                label: Text('Viewer'),
                icon: Icon(Icons.visibility_rounded, size: 17),
              ),
            ],
            selected: {_role},
            onSelectionChanged: (s) {
              setState(() {
                _role = s.first;
                _error = null;
              });
            },
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _pinController,
            obscureText: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _attemptLogin(),
            decoration: InputDecoration(
              labelText: 'Security PIN',
              hintText: _role == UserRole.admin ? 'Default PIN: 1234' : 'Default PIN: 0000',
              prefixIcon: const Icon(Icons.pin_rounded),
              errorText: _error,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: LedgRColors.cobalt,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _attemptLogin,
            icon: const Icon(Icons.lock_open_rounded),
            label: Text(
              'Unlock ${_role == UserRole.admin ? "Admin" : "Viewer"} Workspace',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              final viewerUser = appState.db.users
                  .where((u) => u.role == UserRole.viewer)
                  .firstOrNull;
              _attemptLogin(viewerUser?.pin ?? '0000', UserRole.viewer);
            },
            icon: const Icon(Icons.preview_rounded, size: 18),
            label: const Text('Quick Audit Demo (Read-Only)'),
          ),
        ],
      ),
    );
  }
}
