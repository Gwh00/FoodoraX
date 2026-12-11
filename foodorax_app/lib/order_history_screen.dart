import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';

class OrderHistoryScreen extends StatefulWidget {
  const OrderHistoryScreen({super.key});

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  final int currentUserId = 2; 
  var orders = [];
  bool isLoading = true;
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    fetchOrders();

    _syncTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted) {
        fetchOrders(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  Future<void> fetchOrders({bool silent = false}) async {
    try {
      final response = await http.get(
        Uri.parse('http://127.0.0.1:3000/api/orders/history/$currentUserId'),
      );
      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        final newOrders = data['data'] ?? [];
        if (!silent || jsonEncode(orders) != jsonEncode(newOrders)) {
          if (mounted) {
            setState(() {
              orders = newOrders;
              isLoading = false;
            });
          }
        }
      } else if (!silent && mounted) {
        setState(() => isLoading = false);
      }
    } catch (e) {
      if (!silent && mounted) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading orders: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  dynamic _groupOrders(dynamic rawOrders) {
    final groupedMap = {};

    for (final raw in rawOrders) {
      final order = Map.from(raw);
      final code = (order['pickup_code'] ?? '').toString().trim();
      final groupKey = code.isNotEmpty ? 'code_$code' : 'order_${order['order_id']}';

      final itemAmount = double.tryParse(order['total_amount']?.toString() ?? '0') ?? 0.0;
      final itemOriginal = double.tryParse(order['original_price']?.toString() ?? '0') ?? 0.0;
      final qty = int.tryParse(order['quantity']?.toString() ?? '1') ?? 1;

      if (!groupedMap.containsKey(groupKey)) {
        groupedMap[groupKey] = {
          'group_key': groupKey,
          'pickup_code': code,
          'status': order['status'] ?? 'Processing',
          'total_amount': itemAmount,
          'total_original': itemOriginal * qty,
          'items': [order],
        };
      } else {
        final existing = groupedMap[groupKey];
        existing['total_amount'] = (existing['total_amount'] as double) + itemAmount;
        existing['total_original'] = (existing['total_original'] as double) + (itemOriginal * qty);
        existing['items'].add(order);

        if (order['status'] == 'Pending Pickup') {
          existing['status'] = 'Pending Pickup';
        }
      }
    }

    return groupedMap.values.toList();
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

  void _showOrderDetailsSheet(dynamic group) {
    final items = (group['items'] ?? []) as Iterable;
    final String pickupCode = (group['pickup_code'] ?? '').toString();
    final String status = (group['status'] ?? 'Processing').toString();
    final bool isPending = status == 'Pending Pickup';
    final double totalAmount = double.tryParse(group['total_amount']?.toString() ?? '0') ?? 0.0;
    final double totalOriginal = double.tryParse(group['total_original']?.toString() ?? '0') ?? 0.0;
    final double totalSaved = totalOriginal > totalAmount ? (totalOriginal - totalAmount) : 0.0;

    final String headerTitle = items.length > 1
        ? 'Mystery Box Combo (${items.length} items)'
        : (items.isNotEmpty ? (items.first['meal_name'] ?? 'Order Details').toString() : 'Order Details');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Container(
              margin: const EdgeInsets.only(top: 60),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 6),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                headerTitle,
                                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isPending ? Colors.orange.shade100 : Colors.green.shade100,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isPending ? Icons.access_time_filled : Icons.check_circle,
                                      size: 14,
                                      color: isPending ? Colors.orange.shade800 : Colors.green.shade800,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      status,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: isPending ? Colors.orange.shade800 : Colors.green.shade800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.grey),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (pickupCode.isNotEmpty) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                              decoration: BoxDecoration(
                                color: isPending
                                    ? Colors.deepOrange.withOpacity(0.08)
                                    : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isPending ? Colors.deepOrange : Colors.grey.shade400,
                                  width: 1.5,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.qr_code_2,
                                        color: isPending ? Colors.deepOrange : Colors.grey.shade700,
                                        size: 28,
                                      ),
                                      const SizedBox(width: 10),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            isPending ? 'PICKUP CODE' : 'VERIFIED PICKUP CODE',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: isPending ? Colors.deepOrange : Colors.grey.shade700,
                                            ),
                                          ),
                                          Text(
                                            isPending
                                                ? 'Show this code at the counter'
                                                : 'Order already picked up',
                                            style: const TextStyle(fontSize: 12, color: Colors.black54),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '#$pickupCode',
                                    style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w900,
                                      color: isPending ? Colors.deepOrange : Colors.grey.shade700,
                                      letterSpacing: 2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                          ],
                          Text(
                            'Items in This Order (${items.length})',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87),
                          ),
                          const SizedBox(height: 10),
                          ...items.map((item) {
                            final String mealName = (item['meal_name'] ?? 'Surplus Meal').toString();
                            final String category = (item['category'] ?? 'Food').toString();
                            final String? imageUrl = item['image_url']?.toString();
                            final int orderId = int.tryParse(item['order_id']?.toString() ?? '0') ?? 0;
                            final int qty = int.tryParse(item['quantity']?.toString() ?? '1') ?? 1;
                            final double paid = double.tryParse(item['total_amount']?.toString() ?? '0') ?? 0.0;
                            final double orig = double.tryParse(item['original_price']?.toString() ?? '0') ?? 0.0;

                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade50,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.grey.shade200),
                              ),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: (imageUrl != null && imageUrl.isNotEmpty)
                                        ? Image.network(
                                            'http://127.0.0.1:3000$imageUrl',
                                            width: 52,
                                            height: 52,
                                            fit: BoxFit.cover,
                                            errorBuilder: (context, error, stackTrace) => Container(
                                              width: 52,
                                              height: 52,
                                              color: Colors.orange.shade100,
                                              child: Icon(_getCategoryIcon(category), color: Colors.deepOrange),
                                            ),
                                          )
                                        : Container(
                                            width: 52,
                                            height: 52,
                                            color: Colors.orange.shade100,
                                            child: Icon(_getCategoryIcon(category), color: Colors.deepOrange),
                                          ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          mealName,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.grey.shade200,
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(category, style: const TextStyle(fontSize: 10, color: Colors.black54)),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              'Qty: x$qty • Order #$orderId',
                                              style: const TextStyle(fontSize: 12, color: Colors.grey),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      if (orig > paid && orig > 0)
                                        Text(
                                          'RM ${orig.toStringAsFixed(2)}',
                                          style: const TextStyle(
                                            decoration: TextDecoration.lineThrough,
                                            color: Colors.grey,
                                            fontSize: 11,
                                          ),
                                        ),
                                      Text(
                                        'RM ${paid.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          color: Colors.deepOrange,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade50.withOpacity(0.6),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.orange.shade200),
                            ),
                            child: Column(
                              children: [
                                if (totalOriginal > 0) ...[
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text('Original Retail Value:', style: TextStyle(color: Colors.black54, fontSize: 13)),
                                      Text(
                                        'RM ${totalOriginal.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          decoration: TextDecoration.lineThrough,
                                          color: Colors.grey,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                ],
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text('Total Paid:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                    Text(
                                      'RM ${totalAmount.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 17,
                                        color: Colors.deepOrange,
                                      ),
                                    ),
                                  ],
                                ),
                                if (totalSaved > 0.01) ...[
                                  const Divider(height: 16),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'You Saved:',
                                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green.shade800, fontSize: 13),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: Colors.green.shade600,
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          'Saved RM ${totalSaved.toStringAsFixed(2)}',
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.deepOrange,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Close Details', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final groupedOrders = _groupOrders(orders);

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Orders', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: Colors.deepOrange,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.deepOrange))
          : groupedOrders.isEmpty
              ? const Center(child: Text('No orders yet. Start rescuing food!', style: TextStyle(fontSize: 16)))
              : RefreshIndicator(
                  color: Colors.deepOrange,
                  onRefresh: () => fetchOrders(),
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: groupedOrders.length,
                    itemBuilder: (context, index) {
                      final group = groupedOrders[index];
                      final items = (group['items'] ?? []) as Iterable;
                      final double totalAmount = double.tryParse(group['total_amount']?.toString() ?? '0') ?? 0.0;
                      final String status = (group['status'] ?? 'Processing').toString();
                      final String pickupCode = (group['pickup_code'] ?? '').toString();
                      final bool isPending = status == 'Pending Pickup';

                      final String cardTitle = items.length > 1
                          ? 'Mystery Box Combo (${items.length} items)'
                          : (items.isNotEmpty ? (items.first['meal_name'] ?? 'Mystery Item').toString() : 'Mystery Item');

                      final String itemsPreview = items.map((e) => (e['meal_name'] ?? '').toString()).join(' + ');

                      return Card(
                        elevation: 3,
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: isPending ? Colors.deepOrange.withOpacity(0.4) : Colors.grey.shade300,
                            width: 1.2,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _showOrderDetailsSheet(group),
                          child: Padding(
                            padding: const EdgeInsets.all(14.0),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                CircleAvatar(
                                  backgroundColor: isPending ? Colors.orangeAccent : Colors.green,
                                  child: Icon(
                                    items.length > 1
                                        ? Icons.inventory_2
                                        : (isPending ? Icons.receipt_long : Icons.check_circle),
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        cardTitle,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                      ),
                                      if (items.length > 1) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          itemsPreview,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12, color: Colors.black54),
                                        ),
                                      ],
                                      const SizedBox(height: 4),
                                      Text(
                                        'Status: $status',
                                        style: TextStyle(
                                          color: isPending ? Colors.orange.shade800 : Colors.green.shade700,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                      if (isPending && pickupCode.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                          decoration: BoxDecoration(
                                            color: Colors.deepOrange.withOpacity(0.1),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: Colors.deepOrange, width: 1.2),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Icons.qr_code_2, size: 18, color: Colors.deepOrange),
                                              const SizedBox(width: 6),
                                              Text(
                                                'Pickup Code: #$pickupCode',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.deepOrange,
                                                  fontSize: 14,
                                                  letterSpacing: 1.1,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      'RM ${totalAmount.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                        color: Colors.deepOrange,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text('Details', style: TextStyle(fontSize: 11, color: Colors.grey)),
                                        Icon(Icons.chevron_right, size: 16, color: Colors.grey),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}