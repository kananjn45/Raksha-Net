import 'package:flutter/material.dart';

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "💬 Mesh Offline Messenger",
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          height: 110,
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.grey[50],
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: chatMessages.isEmpty
              ? const Center(
                  child: Text(
                    "No offline mesh text messages yet. Send a note below!",
                    style: TextStyle(color: Colors.black45, fontSize: 12),
                  ),
                )
              : ListView.builder(
                  itemCount: chatMessages.length,
                  itemBuilder: (context, index) {
                    final msg = chatMessages[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: RichText(
                        text: TextSpan(
                          style: const TextStyle(color: Colors.black87, fontSize: 12),
                          children: [
                            TextSpan(
                              text: "[${msg['time']}] ${msg['sender']}: ",
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue),
                            ),
                            TextSpan(text: msg['text']),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                style: const TextStyle(fontSize: 12),
                decoration: const InputDecoration(
                  hintText: "Type offline text message...",
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 6),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue[700],
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              onPressed: () {
                final text = controller.text.trim();
                if (text.isNotEmpty) {
                  onSend(text);
                  controller.clear();
                }
              },
              icon: const Icon(Icons.send, size: 14),
              label: const Text("Send", style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
      ],
    );
  }
}
