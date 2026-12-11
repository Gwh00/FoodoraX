import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'order_history_screen.dart';

class MysteryBoxScreen extends StatefulWidget {
  const MysteryBoxScreen({super.key});

  @override
  State<MysteryBoxScreen> createState() => _MysteryBoxScreenState();
}

class _MysteryBoxScreenState extends State<MysteryBoxScreen> {
  final int currentUserId = 2;
  final int currentRestaurantId = 1;

  String boxStartTime = '19:00';
  String boxEndTime = '21:00';
  bool isBoxOpen = true;
  String countdownText = 'Loading...';
  bool isUnlocking = false;

  Timer? _countdownTimer;
  Timer? _scheduleSyncTimer;

  @override
  void initState() {
    super.initState();
    _fetchBoxSchedule();
    _updateCountdown();

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) _updateCountdown();
    });

    _scheduleSyncTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted) _fetchBoxSchedule();
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _scheduleSyncTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchBoxSchedule() async {
    try {
      final res = await http.get(
        Uri.parse('http://127.0.0.1:3000/api/restaurant/$currentRestaurantId/box-timer'),
      );
      final data = jsonDecode(res.body);
      if (res.statusCode == 200 && data['success'] == true && mounted) {
        setState(() {
          boxStartTime = (data['data']['box_start_time'] ?? '19:00').toString();
          boxEndTime = (data['data']['box_end_time'] ?? '21:00').toString();
        });
        _updateCountdown();
      }
    } catch (_) {}
  }

  void _updateCountdown() {
    final now = DateTime.now();
    final sParts = boxStartTime.split(':').map((e) => int.tryParse(e) ?? 0).toList();
    final eParts = boxEndTime.split(':').map((e) => int.tryParse(e) ?? 0).toList();

    DateTime startDt = DateTime(now.year, now.month, now.day, sParts[0], sParts[1]);
    DateTime endDt = DateTime(now.year, now.month, now.day, eParts[0], eParts[1]);
    if (!endDt.isAfter(startDt)) {
      endDt = endDt.add(const Duration(days: 1));
    }

    final bool openNow = !now.isBefore(startDt) && now.isBefore(endDt);
    final Duration diff = openNow
        ? endDt.difference(now)
        : (now.isBefore(startDt)
            ? startDt.difference(now)
            : startDt.add(const Duration(days: 1)).difference(now));

    final h = diff.inHours.toString().padLeft(2, '0');
    final m = (diff.inMinutes % 60).toString().padLeft(2, '0');
    final s = (diff.inSeconds % 60).toString().padLeft(2, '0');

    setState(() {
      isBoxOpen = openNow;
      countdownText = openNow ? 'Closes in $h:$m:$s' : 'Opens in $h:$m:$s';
    });
  }

  String _formatDisplayTime(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return hhmm;
    final hour = int.tryParse(parts[0]) ?? 19;
    final minute = int.tryParse(parts[1]) ?? 0;
    final period = hour >= 12 ? 'PM' : 'AM';
    final hour12 = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    final minStr = minute.toString().padLeft(2, '0');
    return '$hour12:$minStr $period';
  }

  IconData _getCategoryIcon(String? category) {
    switch (category) {
      case 'Beverage':
        return Icons.local_drink;
      case 'Dessert':
        return Icons.cake;
      case 'Food':
      default:
        return Icons.fastfood;
    }
  }

  Future<void> _unlockMysteryBox({
    required String tierName,
    required double boxPrice,
    required double minValue,
  }) async {
    if (!isBoxOpen) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Mystery Box is only open between ${_formatDisplayTime(boxStartTime)} and ${_formatDisplayTime(boxEndTime)} to rescue daily surplus food.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (isUnlocking) return;
    setState(() => isUnlocking = true);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: Colors.deepOrange)),
    );

    try {
      final response = await http.post(
        Uri.parse('http://127.0.0.1:3000/api/mystery-box/unlock'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'user_id': currentUserId,
          'restaurant_id': currentRestaurantId,
          'box_tier': tierName,
          'box_price': boxPrice,
          'min_value': minValue,
        }),
      );

      if (mounted) Navigator.of(context).pop(); 
      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        if (mounted) {
          _showUnlockedDialog(
            pickupCode: (data['pickup_code'] ?? '').toString(),
            items: (data['items'] ?? []) as Iterable,
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data['message'] ?? 'Unable to unlock Mystery Box right now.'),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Network error: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => isUnlocking = false);
    }
  }

  void _showUnlockedDialog({
    required String pickupCode,
    required Iterable items,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 20),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.deepOrange, Colors.orange],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.25),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.auto_awesome, color: Colors.white, size: 28),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Mystery Box Unlocked!',
                        style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'AI CURATED • 1.5X+ VALUE GUARANTEED',
                          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.deepOrange.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.deepOrange, width: 1.4),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.qr_code_2, color: Colors.deepOrange, size: 26),
                                SizedBox(width: 10),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('PICKUP CODE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.deepOrange)),
                                    Text('Show at counter', style: TextStyle(fontSize: 11, color: Colors.black54)),
                                  ],
                                ),
                              ],
                            ),
                            Text(
                              '#$pickupCode',
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.deepOrange, letterSpacing: 1.5),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),
                      Text(
                        'Your Rescued Items (${items.length})',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 10),

                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 240),
                        child: SingleChildScrollView(
                          child: Column(
                            children: items.map((item) {
                              final name = (item['meal_name'] ?? 'Surplus Meal').toString();
                              final cat = (item['category'] ?? 'Food').toString();
                              final worth = (item['original_price'] ?? '0.00').toString();
                              final img = item['image_url']?.toString();

                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade50,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.grey.shade200),
                                ),
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: (img != null && img.isNotEmpty)
                                          ? Image.network(
                                              'http://127.0.0.1:3000$img',
                                              width: 44,
                                              height: 44,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) => Container(
                                                width: 44,
                                                height: 44,
                                                color: Colors.orange.shade100,
                                                child: Icon(_getCategoryIcon(cat), color: Colors.deepOrange),
                                              ),
                                            )
                                          : Container(
                                              width: 44,
                                              height: 44,
                                              color: Colors.orange.shade100,
                                              child: Icon(_getCategoryIcon(cat), color: Colors.deepOrange),
                                            ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(color: Colors.grey.shade200, borderRadius: BorderRadius.circular(4)),
                                                child: Text(cat, style: const TextStyle(fontSize: 10, color: Colors.black54)),
                                              ),
                                              const SizedBox(width: 6),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(color: Colors.green.shade100, borderRadius: BorderRadius.circular(4)),
                                                child: Text('RESCUED', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green.shade800)),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        const Text('Worth', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                        Text('RM $worth', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),

                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.deepOrange,
                                side: const BorderSide(color: Colors.deepOrange),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: () {
                                Navigator.of(context).pop();
                                Navigator.of(this.context).push(
                                  MaterialPageRoute(builder: (_) => const OrderHistoryScreen()),
                                );
                              },
                              child: const Text('My Orders', style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.deepOrange,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text('Awesome!', style: TextStyle(fontWeight: FontWeight.bold)),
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
  }

  Widget _buildBoxTierCard({
    required String title,
    required String subtitle,
    required double price,
    required double minValue,
    required Color accentColor,
    required Color bgColor,
  }) {
    final bool enabled = isBoxOpen;

    return Opacity(
      opacity: enabled ? 1.0 : 0.55,
      child: Card(
        elevation: enabled ? 3 : 1,
        margin: const EdgeInsets.only(bottom: 16),
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: accentColor.withOpacity(0.45), width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _unlockMysteryBox(
            tierName: title,
            boxPrice: price,
            minValue: minValue,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: accentColor.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.inventory_2, color: accentColor, size: 32),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: accentColor),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(fontSize: 13, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text('Only', style: TextStyle(fontSize: 12, color: Colors.black54)),
                    Text(
                      'RM ${price.toStringAsFixed(0)}',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: accentColor),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Mystery Box', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: Colors.deepOrange,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Let AI curate your meal',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'Choose a budget. Our smart algorithm will scan local surplus and build a combo guaranteed to exceed 1.5x value!',
              style: TextStyle(fontSize: 14, color: Colors.black54),
            ),
            const SizedBox(height: 18),
            Container(
              margin: const EdgeInsets.only(bottom: 18),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isBoxOpen ? Colors.green.shade50 : Colors.red.shade50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isBoxOpen ? Colors.green.shade400 : Colors.red.shade300,
                  width: 1.4,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isBoxOpen ? Icons.local_fire_department : Icons.lock_clock,
                    color: isBoxOpen ? Colors.deepOrange : Colors.redAccent,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isBoxOpen ? 'SDG 12 Surplus Clearance LIVE!' : 'Mystery Box Currently Closed',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: isBoxOpen ? Colors.green.shade900 : Colors.red.shade900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Daily Window: ${_formatDisplayTime(boxStartTime)} - ${_formatDisplayTime(boxEndTime)}',
                          style: const TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isBoxOpen ? Colors.deepOrange : Colors.grey.shade700,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      countdownText,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),

            _buildBoxTierCard(
              title: 'Bronze Box',
              subtitle: 'Guaranteed RM 12+ Value',
              price: 8.0,
              minValue: 12.0,
              accentColor: const Color(0xFF8D5524),
              bgColor: const Color(0xFFFFF8F2),
            ),
            _buildBoxTierCard(
              title: 'Silver Box',
              subtitle: 'Guaranteed RM 18+ Value',
              price: 12.0,
              minValue: 18.0,
              accentColor: const Color(0xFF455A64),
              bgColor: const Color(0xFFF5F8FA),
            ),
            _buildBoxTierCard(
              title: 'Gold Box',
              subtitle: 'Guaranteed RM 27+ Value. Usually a Feast!',
              price: 18.0,
              minValue: 27.0,
              accentColor: const Color(0xFFB8860B),
              bgColor: const Color(0xFFFFFDF0),
            ),
          ],
        ),
      ),
    );
  }
}