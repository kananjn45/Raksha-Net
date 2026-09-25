import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/constants/app_constants.dart';

class SosCountdownDialog {
  static void show(
    BuildContext context, {
    required Function(String type, String severity, String note) onConfirmed,
  }) {
    String selectedType = AppConstants.typeMedical;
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

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  const Icon(Icons.warning, color: Colors.red, size: 28),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Confirm SOS ($countdown s)",
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      "SOS Alert will broadcast to all nearby mesh nodes automatically in:",
                      style: TextStyle(fontSize: 13, color: Colors.black87),
                    ),
                    const SizedBox(height: 12),
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: Colors.red[100],
                      child: Text(
                        "$countdown",
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: selectedType,
                      decoration: const InputDecoration(
                        labelText: "Emergency Type",
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      items: const [
                        DropdownMenuItem(value: AppConstants.typeMedical, child: Text("🏥 Medical / Accident")),
                        DropdownMenuItem(value: AppConstants.typeSecurity, child: Text("🚨 Security Threat")),
                        DropdownMenuItem(value: AppConstants.typeFire, child: Text("🔥 Fire Hazard")),
                      ],
                      onChanged: (val) {
                        if (val != null) setDialogState(() => selectedType = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteController,
                      decoration: const InputDecoration(
                        hintText: "e.g. Trapped near Lab 3",
                        labelText: "Emergency Note",
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Colors.grey[700]),
                  onPressed: () {
                    timer?.cancel();
                    Navigator.of(dialogContext).pop();
                  },
                  child: const Text("CANCEL"),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red[700],
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () {
                    timer?.cancel();
                    Navigator.of(dialogContext).pop();
                    onConfirmed(selectedType, selectedSeverity, noteController.text.trim());
                  },
                  child: const Text("SEND NOW"),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
