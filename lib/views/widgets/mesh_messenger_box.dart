import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class MeshMessengerBox extends StatelessWidget {
  final List<Map<String, String>> chatMessages;
  final TextEditingController controller;
  final Function(String message) onSend;

  const MeshMessengerBox({
    super.key,
    required this.chatMessages,
    required this.controller,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.slate200),
        boxShadow: [
          BoxShadow(
            color: AppTheme.violet600.withOpacity(0.04),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: const [
                  Icon(Icons.chat_bubble_outline_rounded, size: 16, color: AppTheme.slate700),
                  SizedBox(width: 8),
                  Text(
                    "Mesh Offline Messenger",
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.slate800,
                    ),
                  ),
                ],
              ),
              const Text(
                "Zero Internet Required",
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.slate400,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Quick Canned Replies Horizontal Ribbon
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildCannedPill(
                  label: "Send Location",
                  bg: const Color(0xFFF8FAFC),
                  textColor: AppTheme.slate800,
                  borderColor: AppTheme.slate200,
                  onTap: () => onSend("Live coordinates shared via mesh for emergency response."),
                ),
                const SizedBox(width: 6),
                _buildCannedPill(
                  label: "Suspicious activity",
                  bg: AppTheme.warningAmberTint,
                  textColor: AppTheme.warningAmber,
                  borderColor: AppTheme.warningAmberBorder,
                  onTap: () => onSend("Alert: Suspicious person is following me. Tracking route."),
                ),
                const SizedBox(width: 6),
                _buildCannedPill(
                  label: "Need assistance",
                  bg: const Color(0xFFFEF2F2),
                  textColor: const Color(0xFFDC2626),
                  borderColor: const Color(0xFFFECACA),
                  onTap: () => onSend("Urgent: Need immediate assistance! Approaching safe point."),
                ),
                const SizedBox(width: 6),
                _buildCannedPill(
                  label: "Safe location reached",
                  bg: const Color(0xFFECFDF5),
                  textColor: const Color(0xFF047857),
                  borderColor: const Color(0xFFA7F3D0),
                  onTap: () => onSend("Status Update: I have reached a secure safe location."),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Message Transcript Container
          Container(
            height: 140,
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.slate50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.slate200),
            ),
            child: chatMessages.isEmpty
                ? const Center(
                    child: Text(
                      "No offline mesh broadcast messages yet.\nSelect a quick canned reply or type below.",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.slate400, fontSize: 11),
                    ),
                  )
                : ListView.separated(
                    itemCount: chatMessages.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final msg = chatMessages[index];
                      final isMe = msg['sender'] == "Me";

                      return Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isMe ? AppTheme.violet50 : Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isMe
                                ? AppTheme.violet200
                                : AppTheme.slate200,
                            width: 0.8,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  "[${msg['time'] ?? 'Now'}] ${msg['sender']}",
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: isMe
                                        ? AppTheme.violet800
                                        : AppTheme.pink600,
                                  ),
                                ),
                                Text(
                                  isMe ? "Broadcasted" : "Mesh 1-Hop",
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w600,
                                    color: isMe
                                        ? AppTheme.violet600
                                        : AppTheme.slate400,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              msg['text'] ?? '',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.slate800,
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 10),

          // Input Bar
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  style: const TextStyle(fontSize: 11.5, color: AppTheme.slate800),
                  decoration: InputDecoration(
                    hintText: "Type offline broadcast message...",
                    hintStyle: const TextStyle(fontSize: 11, color: AppTheme.slate400),
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    filled: true,
                    fillColor: AppTheme.slate50,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppTheme.slate300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppTheme.violet600, width: 1.5),
                    ),
                  ),
                  onSubmitted: (val) {
                    final text = val.trim();
                    if (text.isNotEmpty) {
                      onSend(text);
                      controller.clear();
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () {
                  final text = controller.text.trim();
                  if (text.isNotEmpty) {
                    onSend(text);
                    controller.clear();
                  }
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: AppTheme.violetPinkGradient,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.violet600.withOpacity(0.25),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Text("Send", style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.white)),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward_rounded, size: 14, color: Colors.white),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCannedPill({
    required String label,
    required Color bg,
    required Color textColor,
    required Color borderColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderColor),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
      ),
    );
  }
}
