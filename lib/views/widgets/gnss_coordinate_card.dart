import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/location_helper.dart';

class GnssCoordinateCard extends StatefulWidget {
  final GnssLocationData? locationData;
  final VoidCallback? onRefresh;

  const GnssCoordinateCard({
    super.key,
    this.locationData,
    this.onRefresh,
  });

  @override
  State<GnssCoordinateCard> createState() => _GnssCoordinateCardState();
}

class _GnssCoordinateCardState extends State<GnssCoordinateCard> {
  bool _isCopied = false;

  void _copyCoordinates() {
    final gnss = widget.locationData;
    if (gnss == null) return;

    final text = "${gnss.formattedCoordinates} (${gnss.formattedAccuracy})\nMap: ${gnss.googleMapsUrl}";
    Clipboard.setData(ClipboardData(text: text));

    setState(() {
      _isCopied = true;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("📍 GNSS Coordinates & Google Maps Pin copied to clipboard!"),
        backgroundColor: AppTheme.tacticalIndigo,
        duration: Duration(seconds: 2),
      ),
    );

    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _isCopied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final gnss = widget.locationData;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.slate200),
        boxShadow: [
          BoxShadow(
            color: AppTheme.violet600.withOpacity(0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppTheme.violet50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.satellite_alt_rounded,
                      size: 19,
                      color: AppTheme.violet600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            "GNSS Satellite Location",
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.slate800,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: gnss?.isFromCache == true
                                  ? const Color(0xFFFFFBEB)
                                  : AppTheme.meshGreen50,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: gnss?.isFromCache == true
                                    ? const Color(0xFFFDE68A)
                                    : AppTheme.meshGreen500.withOpacity(0.4),
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              gnss?.isFromCache == true
                                  ? "CACHED FIX"
                                  : "LIVE GNSS",
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                color: gnss?.isFromCache == true
                                    ? const Color(0xFF92400E)
                                    : AppTheme.meshGreen700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 1),
                      Text(
                        gnss != null
                            ? "${gnss.formattedCoordinates} • ${gnss.formattedAccuracy}"
                            : "Acquiring high-accuracy GNSS fix...",
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.slate500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              InkWell(
                onTap: _copyCoordinates,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: _isCopied ? AppTheme.meshGreen50 : AppTheme.slate100,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _isCopied
                          ? AppTheme.meshGreen500
                          : AppTheme.slate200,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isCopied
                            ? Icons.check_circle_rounded
                            : Icons.content_copy_rounded,
                        size: 13,
                        color: _isCopied
                            ? AppTheme.meshGreen700
                            : AppTheme.slate600,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _isCopied ? "Copied" : "Copy Pin",
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: _isCopied
                              ? AppTheme.meshGreen700
                              : AppTheme.slate700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (gnss != null && gnss.altitude > 0) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.slate50,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "Elevation: ${gnss.altitude.toStringAsFixed(1)}m ASL • ${gnss.fixAgeText}",
                    style: const TextStyle(fontSize: 9.5, color: AppTheme.slate500),
                  ),
                  Text(
                    "Police ERSS Dispatch Tag Ready",
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.meshGreen700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
