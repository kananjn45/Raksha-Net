import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/constants/app_constants.dart';

class SosCountdownDialog {
  static void show(
    BuildContext context, {
    String initialNote = "",
    String initialType = AppConstants.typeSecurity,
    required Function(String type, String severity, String note) onConfirmed,
    VoidCallback? onCancelled,
  }) {
    String selectedType = initialType;
    String selectedSeverity = AppConstants.severityCritical;
    final noteController = TextEditingController(text: initialNote);
    int countdown = 10; // 10-second false alarm grace period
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

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 30),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      "🚨 Emergency Triggered",
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.amber[50],
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.amber[300]!),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.timer_outlined, color: Colors.amber[900], size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "False Alarm Grace Period: Alert will dispatch in $countdown seconds.",
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.amber[950],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Countdown Ring
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 80,
                          height: 80,
                          child: CircularProgressIndicator(
                            value: countdown / 10.0,
                            strokeWidth: 6,
                            backgroundColor: Colors.red[100],
                            valueColor: const AlwaysStoppedAnimation<Color>(Colors.red),
                          ),
                        ),
                        Text(
                          "$countdown",
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Colors.red,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    DropdownButtonFormField<String>(
                      initialValue: selectedType,
                      decoration: const InputDecoration(
                        labelText: "Incident Type",
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      items: const [
                        DropdownMenuItem(value: AppConstants.typeSecurity, child: Text("🚨 Physical Threat / Assault")),
                        DropdownMenuItem(value: AppConstants.typeMedical, child: Text("🏥 Medical Trauma / Accident")),
                        DropdownMenuItem(value: AppConstants.typeFire, child: Text("🔥 Fire / Trapped Hazard")),
                      ],
                      onChanged: (val) {
                        if (val != null) setDialogState(() => selectedType = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteController,
                      decoration: const InputDecoration(
                        hintText: "e.g. Trapped near Block 2 or Need Police",
                        labelText: "Emergency Note",
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                    ),
                  ],
                ),
              ),
              actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              actions: [
                // Prominent False Alarm Cancel Button
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.green[800],
                    side: BorderSide(color: Colors.green[700]!, width: 1.5),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  onPressed: () {
                    timer?.cancel();
                    Navigator.of(dialogContext).pop();
                    onCancelled?.call();
                  },
                  icon: const Icon(Icons.cancel_outlined, size: 18),
                  label: const Text("CANCEL (FALSE ALARM)", style: TextStyle(fontWeight: FontWeight.bold)),
                ),

                // Urgent Direct Dispatch Now Button
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red[700],
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  onPressed: () {
                    timer?.cancel();
                    Navigator.of(dialogContext).pop();
                    onConfirmed(selectedType, selectedSeverity, noteController.text.trim());
                  },
                  icon: const Icon(Icons.send_rounded, size: 16),
                  label: const Text("DISPATCH NOW", style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
