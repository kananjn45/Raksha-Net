import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../services/hybrid_network_service.dart';

class HackathonDemoDialog extends StatefulWidget {
  final HybridNetworkService hybridService;
  final VoidCallback onTriggerDemoAlert;

  const HackathonDemoDialog({
    super.key,
    required this.hybridService,
    required this.onTriggerDemoAlert,
  });

  static void show(
    BuildContext context, {
    required HybridNetworkService hybridService,
    required VoidCallback onTriggerDemoAlert,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => HackathonDemoDialog(
        hybridService: hybridService,
        onTriggerDemoAlert: onTriggerDemoAlert,
      ),
    );
  }

  @override
  State<HackathonDemoDialog> createState() => _HackathonDemoDialogState();
}

class _HackathonDemoDialogState extends State<HackathonDemoDialog> {
  int _currentStep = 0; // 0 = idle, 1..4 = active steps
  bool _isRunningAutoDemo = false;
  final List<String> _demoLogs = [];

  void _addLog(String msg) {
    if (mounted) {
      setState(() {
        final time = DateTime.now().toIso8601String().substring(11, 19);
        _demoLogs.insert(0, "[$time] $msg");
      });
    }
  }

  Future<void> _runFullAutomatedDemo() async {
    if (_isRunningAutoDemo) return;
    setState(() {
      _isRunningAutoDemo = true;
      _currentStep = 1;
      _demoLogs.clear();
    });

    // Step 1: Victim in Dead Zone
    _addLog("🚨 [STEP 1: DISTRESS IN DEADZONE] Woman in dark basement parking with 0 cellular bars triggers discreet SOS.");
    _addLog("📦 Packet ALERT_WOMEN_SAFETY_01 created. Lat: 28.7585, Lng: 77.1093. Enqueued in local Outbox.");
    await Future.delayed(const Duration(milliseconds: 2500));

    // Step 2: ESP32 Smart Pendant
    if (!mounted) return;
    setState(() => _currentStep = 2);
    _addLog("🛡️ [STEP 2: SMART PENDANT] Audio scream sensor (GPIO 18) triggered! 110dB Piezo deterrence siren armed.");
    _addLog("📡 ESP-NOW Multi-Hop Broadcast: Transmitting emergency packet across 2.4GHz RF Channel 1.");
    await Future.delayed(const Duration(milliseconds: 2500));

    // Step 3: Guardian Mesh Hopping
    if (!mounted) return;
    setState(() => _currentStep = 3);
    _addLog("📱 [STEP 3: GUARDIAN MESH] Packet hopped to nearby bystander's offline phone via BLE. TTL 5 -> 4.");
    _addLog("🔄 Hopping forward: Bystander Phone -> Security Guard Station Phone. Zero internet required.");
    await Future.delayed(const Duration(milliseconds: 2500));

    // Step 4: Relay Catches Signal -> Police 112 & Women Helpline 1091
    if (!mounted) return;
    setState(() => _currentStep = 4);
    _addLog("📶 [STEP 4: RELAY CATCHES SIGNAL] Guard station phone has 4G LTE! Emergency Services Bridge activated.");
    _addLog("🚓 [POLICE 112 DISPATCHED] Live GPS coordinates transmitted to Central Police Control Room & Women Helpline 1091!");
    _addLog("✅ [VICTIM CONFIRMATION] Mesh reverse ACK delivered to victim: 'POLICE PCR PATROL 400M AWAY EN ROUTE'.");

    widget.onTriggerDemoAlert();

    await Future.delayed(const Duration(milliseconds: 2000));
    if (mounted) {
      setState(() {
        _isRunningAutoDemo = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 440),
        color: Colors.white,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFFB91C1C), Color(0xFF1E293B)],
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.shield_rounded, color: Colors.amber, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            "🏆 Women Safety Pitch Engine",
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            "Dead-Zone Mesh Hopping to Police 112 Dispatch",
                            style: TextStyle(fontSize: 10, color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Step Progression Indicators
                    _buildStepCard(
                      stepNum: 1,
                      title: "1. Distress in Zero-Signal Dead Zone",
                      desc: "Woman in basement parking / elevator triggers discreet SOS. Packet queues in local outbox.",
                      isActive: _currentStep == 1,
                      isCompleted: _currentStep > 1,
                      badgeColor: AppTheme.crimson600,
                    ),
                    const SizedBox(height: 6),
                    _buildStepCard(
                      stepNum: 2,
                      title: "2. Smart Pendant Acoustic Scream & RF Hop",
                      desc: "Hardware detects scream spike (GPIO 18), arms 110dB buzzer (GPIO 19), transmits ESP-NOW RF.",
                      isActive: _currentStep == 2,
                      isCompleted: _currentStep > 2,
                      badgeColor: const Color(0xFF0EA5E9),
                    ),
                    const SizedBox(height: 6),
                    _buildStepCard(
                      stepNum: 3,
                      title: "3. P2P Guardian Mesh Relay",
                      desc: "Distress signal hops through nearby bystander phones over offline BLE mesh without cellular internet.",
                      isActive: _currentStep == 3,
                      isCompleted: _currentStep > 3,
                      badgeColor: AppTheme.tacticalIndigo,
                    ),
                    const SizedBox(height: 6),
                    _buildStepCard(
                      stepNum: 4,
                      title: "4. Relay Catches Signal ➔ Police 112 Dispatched!",
                      desc: "The moment any relay node gets signal, it automatically dispatches live GPS to Police 112 & Women Helpline 1091.",
                      isActive: _currentStep == 4,
                      isCompleted: _currentStep >= 4 && !_isRunningAutoDemo,
                      badgeColor: AppTheme.meshGreen600,
                    ),
                    const SizedBox(height: 12),

                    // Terminal Live Telemetry Feed
                    Container(
                      width: double.infinity,
                      height: 120,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1E293B)),
                      ),
                      child: _demoLogs.isEmpty
                          ? const Center(
                              child: Text(
                                "Tap 'Run 12s Pitch Demo' below to execute the live Women Safety multi-hop simulation for judges.",
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Color(0xFF64748B),
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                ),
                              ),
                            )
                          : ListView.builder(
                              itemCount: _demoLogs.length,
                              itemBuilder: (ctx, idx) {
                                final log = _demoLogs[idx];
                                Color c = const Color(0xFFE2E8F0);
                                if (log.contains("STEP 1") || log.contains("DEADZONE")) c = const Color(0xFFF87171);
                                if (log.contains("STEP 2") || log.contains("PENDANT")) c = const Color(0xFF38BDF8);
                                if (log.contains("STEP 3") || log.contains("MESH")) c = const Color(0xFF818CF8);
                                if (log.contains("STEP 4") || log.contains("POLICE")) c = const Color(0xFF4ADE80);
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 1.5),
                                  child: Text(
                                    log,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 9.5,
                                      color: c,
                                      height: 1.25,
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 14),

                    // Primary Demo Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _isRunningAutoDemo
                              ? AppTheme.crimson700
                              : AppTheme.crimson600,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _isRunningAutoDemo ? null : _runFullAutomatedDemo,
                        icon: _isRunningAutoDemo
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              )
                            : const Icon(Icons.rocket_launch_rounded, size: 18),
                        label: Text(
                          _isRunningAutoDemo ? "Simulating Relay to Police 112..." : "Run 12s Hackathon Pitch Demo",
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepCard({
    required int stepNum,
    required String title,
    required String desc,
    required bool isActive,
    required bool isCompleted,
    required Color badgeColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isActive
            ? badgeColor.withValues(alpha: 0.08)
            : (isCompleted ? AppTheme.meshGreen50 : AppTheme.slate50),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isActive
              ? badgeColor
              : (isCompleted ? AppTheme.meshGreen500 : AppTheme.slate200),
          width: isActive ? 1.5 : 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: isCompleted
                  ? AppTheme.meshGreen600
                  : (isActive ? badgeColor : AppTheme.slate300),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: isCompleted
                ? const Icon(Icons.check_rounded, color: Colors.white, size: 14)
                : Text(
                    "$stepNum",
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isActive ? badgeColor : AppTheme.slate800,
                  ),
                ),
                Text(
                  desc,
                  style: const TextStyle(fontSize: 9.5, color: AppTheme.slate500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
