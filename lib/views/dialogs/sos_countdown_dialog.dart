import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';

class SosCountdownDialog {
  static void show(
    BuildContext context, {
    required Function(String type, String severity, String note) onConfirmed,
  }) {
    String selectedType = AppConstants.typeHarassment;
    String selectedSeverity = AppConstants.severityCritical;
    final noteController = TextEditingController();
    int countdown = 5;
    Timer? timer;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            timer ??= Timer.periodic(const Duration(seconds: 1), (t) {
              if (countdown > 1) {
                setDialogState(() {
                  countdown--;
                });
              } else {
                t.cancel();
                Navigator.of(dialogContext).pop();
                onConfirmed(selectedType, selectedSeverity, noteController.text.trim());
              }
            });

            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              clipBehavior: Clip.antiAlias,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 380),
                color: Colors.white,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Top Header
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [AppTheme.crimson700, AppTheme.crimson600],
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 22),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  "Confirm Emergency SOS",
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  "Auto-broadcasting in $countdown seconds",
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: Colors.white.withOpacity(0.85),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Concentric Circular Countdown
                          Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppTheme.crimson50,
                              border: Border.all(color: AppTheme.crimson600, width: 2.5),
                              boxShadow: [
                                BoxShadow(
                                  color: AppTheme.crimson600.withOpacity(0.2),
                                  blurRadius: 14,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              "$countdown",
                              style: const TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.crimson700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Emergency Type Selector
                          DropdownButtonFormField<String>(
                            initialValue: selectedType,
                            decoration: InputDecoration(
                              labelText: "Emergency Type",
                              labelStyle: const TextStyle(fontSize: 12, color: AppTheme.slate600),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              filled: true,
                              fillColor: AppTheme.slate50,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(color: AppTheme.slate300),
                              ),
                            ),
                            items: const [
                              DropdownMenuItem(value: AppConstants.typeHarassment, child: Text("🚨 Physical Threat / Assault")),
                              DropdownMenuItem(value: AppConstants.typeStalking, child: Text("⚠️ Stalking / Suspicious Follower")),
                              DropdownMenuItem(value: AppConstants.typeScream, child: Text("🎙️ Scream Spike / Cry for Help")),
                              DropdownMenuItem(value: AppConstants.typeMedical, child: Text("🏥 Medical Distress / Injury")),
                            ],
                            onChanged: (val) {
                              if (val != null) setDialogState(() => selectedType = val);
                            },
                          ),
                          const SizedBox(height: 10),

                          // Emergency Note Input
                          TextField(
                            controller: noteController,
                            style: const TextStyle(fontSize: 12),
                            decoration: InputDecoration(
                              hintText: "e.g. Trapped near Gate 3",
                              hintStyle: const TextStyle(fontSize: 11, color: AppTheme.slate400),
                              labelText: "Emergency Note (Optional)",
                              labelStyle: const TextStyle(fontSize: 12, color: AppTheme.slate600),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              filled: true,
                              fillColor: AppTheme.slate50,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(color: AppTheme.slate300),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Action Buttons
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppTheme.slate700,
                                    side: const BorderSide(color: AppTheme.slate300),
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: () {
                                    timer?.cancel();
                                    Navigator.of(dialogContext).pop();
                                  },
                                  child: const Text("CANCEL", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.crimson700,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: () {
                                    timer?.cancel();
                                    Navigator.of(dialogContext).pop();
                                    onConfirmed(selectedType, selectedSeverity, noteController.text.trim());
                                  },
                                  child: const Text("SEND NOW", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
