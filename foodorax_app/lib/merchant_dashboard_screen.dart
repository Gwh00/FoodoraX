import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/link.dart';

class MerchantDashboardScreen extends StatefulWidget {
  const MerchantDashboardScreen({super.key});

  @override
  State<MerchantDashboardScreen> createState() => _MerchantDashboardScreenState();
}

class _MerchantDashboardScreenState extends State<MerchantDashboardScreen> {
  int _currentIndex = 0;
  final int currentRestaurantId = 1;

  var merchantMeals = [];
  var merchantOrders = [];
  bool isLoading = true;
  Timer? _syncTimer;

  String boxStartTime = '19:00';
  String boxEndTime = '21:00';
  bool isBoxOpen = false;

  static const String _merchantFeedbackResponsesUrl =
      'https://docs.google.com/spreadsheets/d/1h_8B5NrjyEwXZdF_4GdAhoEEdNAN0LUxYRxtcO_4aWA/edit?resourcekey=&gid=1276380966#gid=1276380966';

  @override
  void initState() {
    super.initState();
    fetchMerchantMeals();
    fetchMerchantOrders();
    fetchBoxTimer();

    _syncTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted) {
        fetchMerchantOrders(silent: true);
        fetchMerchantMeals(silent: true);
        fetchBoxTimer(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  Future<void> fetchBoxTimer({bool silent = false}) async {
    try {
      final response = await http.get(
        Uri.parse('http://127.0.0.1:3000/api/restaurant/$currentRestaurantId/box-timer'),
      );
      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        final timerData = data['data'];
        final newStart = (timerData['box_start_time'] ?? '19:00').toString();
        final newEnd = (timerData['box_end_time'] ?? '21:00').toString();
        final newOpen = timerData['is_open'] == true;

        if (!silent || newStart != boxStartTime || newEnd != boxEndTime || newOpen != isBoxOpen) {
          if (mounted) {
            setState(() {
              boxStartTime = newStart;
              boxEndTime = newEnd;
              isBoxOpen = newOpen;
            });
          }
        }
      }
    } catch (e) {
      //
    }
  }

  Future<void> updateBoxTimer(String startStr, String endStr) async {
    try {
      final response = await http.put(
        Uri.parse('http://127.0.0.1:3000/api/restaurant/$currentRestaurantId/box-timer'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'box_start_time': startStr,
          'box_end_time': endStr,
        }),
      );
      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        await fetchBoxTimer();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Mystery Box schedule updated: ${_formatDisplayTime(startStr)} - ${_formatDisplayTime(endStr)}'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update timer: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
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

  String _timeOfDayTo24String(TimeOfDay t) {
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  TimeOfDay _parseTimeOfDay(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return const TimeOfDay(hour: 19, minute: 0);
    return TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 19,
      minute: int.tryParse(parts[1]) ?? 0,
    );
  }

  void showEditBoxTimerDialog() {
    TimeOfDay selectedStart = _parseTimeOfDay(boxStartTime);
    TimeOfDay selectedEnd = _parseTimeOfDay(boxEndTime);

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              title: const Row(
                children: [
                  Icon(Icons.timer, color: Colors.deepOrange),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Edit Mystery Box Timer',
                      style: TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.green.shade200),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.eco, color: Colors.green.shade700, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'SDG 12 Zero Food Waste: Set the daily closing window (e.g. 2 hours before closing) when customers can rescue Mystery Boxes.',
                              style: TextStyle(fontSize: 12, color: Colors.green.shade900),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Opening Time (Start)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black54)),
                    const SizedBox(height: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        final picked = await showTimePicker(context: context, initialTime: selectedStart);
                        if (picked != null) {
                          setDialogState(() => selectedStart = picked);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.teal.shade300),
                          borderRadius: BorderRadius.circular(12),
                          color: Colors.teal.withOpacity(0.04),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _formatDisplayTime(_timeOfDayTo24String(selectedStart)),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            const Icon(Icons.access_time, color: Colors.teal),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text('Closing Time (End)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black54)),
                    const SizedBox(height: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        final picked = await showTimePicker(context: context, initialTime: selectedEnd);
                        if (picked != null) {
                          setDialogState(() => selectedEnd = picked);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.deepOrange.shade300),
                          borderRadius: BorderRadius.circular(12),
                          color: Colors.deepOrange.withOpacity(0.04),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _formatDisplayTime(_timeOfDayTo24String(selectedEnd)),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            const Icon(Icons.timer_off_outlined, color: Colors.deepOrange),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Quick Presets:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black54)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ActionChip(
                          avatar: const Icon(Icons.nights_stay, size: 16, color: Colors.teal),
                          label: const Text('7:00 PM - 9:00 PM', style: TextStyle(fontSize: 12)),
                          onPressed: () {
                            setDialogState(() {
                              selectedStart = const TimeOfDay(hour: 19, minute: 0);
                              selectedEnd = const TimeOfDay(hour: 21, minute: 0);
                            });
                          },
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.flash_on, size: 16, color: Colors.deepOrange),
                          label: const Text('Open Next 2 Hours (Demo)', style: TextStyle(fontSize: 12)),
                          onPressed: () {
                            final now = DateTime.now();
                            final twoHoursLater = now.add(const Duration(hours: 2));
                            setDialogState(() {
                              selectedStart = TimeOfDay(hour: now.hour, minute: now.minute);
                              selectedEnd = TimeOfDay(hour: twoHoursLater.hour, minute: twoHoursLater.minute);
                            });
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepOrange,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () async {
                    final sStr = _timeOfDayTo24String(selectedStart);
                    final eStr = _timeOfDayTo24String(selectedEnd);
                    Navigator.of(context).pop();
                    await updateBoxTimer(sStr, eStr);
                  },
                  icon: const Icon(Icons.check, size: 18),
                  label: const Text('Save Timer'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> fetchMerchantMeals({bool silent = false}) async {
    try {
      final response = await http.get(Uri.parse('http://127.0.0.1:3000/api/restaurant/$currentRestaurantId/meals'));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        final newMeals = data['data'] ?? [];
        if (!silent || jsonEncode(merchantMeals) != jsonEncode(newMeals)) {
          if (mounted) {
            setState(() {
              merchantMeals = newMeals;
              isLoading = false;
            });
          }
        }
      }
    } catch (e) {
      if (!silent && mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  Future<void> fetchMerchantOrders({bool silent = false}) async {
    try {
      final response = await http.get(Uri.parse('http://127.0.0.1:3000/api/restaurant/$currentRestaurantId/orders'));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        final newOrders = data['data'] ?? [];
        if (!silent || jsonEncode(merchantOrders) != jsonEncode(newOrders)) {
          if (mounted) {
            setState(() {
              merchantOrders = newOrders;
            });
          }
        }
      }
    } catch (e) {
      // 
    }
  }

  dynamic _groupMerchantOrders(dynamic rawOrders) {
    final groupedMap = {};

    for (final raw in rawOrders) {
      final order = Map.from(raw);
      final code = (order['pickup_code'] ?? '').toString().trim();
      final groupKey = code.isNotEmpty ? 'code_$code' : 'order_${order['order_id']}';
      final itemAmount = double.tryParse(order['total_amount']?.toString() ?? '0') ?? 0.0;
      final subItems = (order['items'] is Iterable) ? (order['items'] as Iterable).toList() : [order];

      if (!groupedMap.containsKey(groupKey)) {
        groupedMap[groupKey] = {
          'group_key': groupKey,
          'representative_order_id': order['order_id'],
          'pickup_code': code,
          'customer_name': order['customer_name'] ?? 'Unknown',
          'status': order['status'] ?? 'Processing',
          'total_amount': itemAmount,
          'items': subItems,
        };
      } else {
        final existing = groupedMap[groupKey];
        existing['total_amount'] = (existing['total_amount'] as double) + itemAmount;
        existing['items'].addAll(subItems);

        if (order['status'] == 'Pending Pickup') {
          existing['status'] = 'Pending Pickup';
        }
      }
    }

    return groupedMap.values.toList();
  }

  void _showMerchantOrderDetails(dynamic group) {
    final items = (group['items'] ?? []) as Iterable;
    final String status = (group['status'] ?? 'Processing').toString();
    final bool isPending = status == 'Pending Pickup';
    final String customerName = (group['customer_name'] ?? 'Unknown').toString();
    final double totalAmount = double.tryParse(group['total_amount']?.toString() ?? '0') ?? 0.0;

    final String title = items.length > 1
        ? 'Mystery Box Combo (${items.length} items)'
        : (items.isNotEmpty ? (items.first['meal_name'] ?? 'Order Details').toString() : 'Order Details');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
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
                    decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 4),
                              Text('Customer: $customerName • $status', style: const TextStyle(color: Colors.grey, fontSize: 13)),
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
                          Text('Items to Prepare (${items.length}):', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                          const SizedBox(height: 10),
                          ...items.map((item) {
                            final String mealName = (item['meal_name'] ?? 'Item').toString();
                            final int orderId = int.tryParse(item['order_id']?.toString() ?? '0') ?? 0;
                            final double price = double.tryParse(item['total_amount']?.toString() ?? '0') ?? 0.0;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade50,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.grey.shade200),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(mealName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                      Text('Order ID: #$orderId • Qty: 1', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                    ],
                                  ),
                                  Text('RM ${price.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal)),
                                ],
                              ),
                            );
                          }),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Total Order Value:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                              Text('RM ${totalAmount.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.teal)),
                            ],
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
                          backgroundColor: Colors.teal,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          if (isPending) {
                            showVerifyPickupDialog(group['representative_order_id'], items.length);
                          }
                        },
                        child: Text(
                          isPending ? 'Verify Code & Approve Order' : 'Close',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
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

  Future<void> showVerifyPickupDialog(int orderId, int itemCount) async {
    final TextEditingController codeController = TextEditingController();
    String? errorMessage;
    bool isVerifying = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Row(
                children: [
                  Icon(Icons.verified_user, color: Colors.teal),
                  SizedBox(width: 8),
                  Text('Verify Pickup Code', style: TextStyle(color: Colors.teal, fontWeight: FontWeight.bold)),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    itemCount > 1
                        ? 'Enter the customer\'s 4-digit code once to complete all $itemCount items in this combo:'
                        : 'Ask the customer for their 4-digit pickup code to complete this order:',
                    style: const TextStyle(fontSize: 14, color: Colors.black87),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: codeController,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, letterSpacing: 8),
                    decoration: InputDecoration(
                      hintText: '0000',
                      counterText: '',
                      errorText: errorMessage,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Colors.teal, width: 2),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isVerifying ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white),
                  onPressed: isVerifying
                      ? null
                      : () async {
                          final enteredCode = codeController.text.trim();
                          if (enteredCode.length != 4) {
                            setDialogState(() => errorMessage = 'Please enter a 4-digit code.');
                            return;
                          }

                          setDialogState(() {
                            isVerifying = true;
                            errorMessage = null;
                          });

                          try {
                            final response = await http.post(
                              Uri.parse('http://127.0.0.1:3000/api/orders/verify-pickup'),
                              headers: {'Content-Type': 'application/json'},
                              body: jsonEncode({
                                'order_id': orderId,
                                'pickup_code': enteredCode,
                              }),
                            );
                            final data = jsonDecode(response.body);

                            if (response.statusCode == 200 && data['success'] == true) {
                              if (context.mounted) Navigator.of(context).pop();
                              fetchMerchantOrders();
                              if (mounted) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Pickup verified! Entire order marked as Completed.'),
                                    backgroundColor: Colors.green,
                                  ),
                                );
                              }
                            } else {
                              setDialogState(() {
                                isVerifying = false;
                                errorMessage = data['message'] ?? 'Incorrect pickup code.';
                              });
                            }
                          } catch (e) {
                            setDialogState(() {
                              isVerifying = false;
                              errorMessage = 'Connection error. Please try again.';
                            });
                          }
                        },
                  child: isVerifying
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Text('Verify & Complete'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> deleteFoodItem(int mealId) async {
    bool confirm = await showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete Item', style: TextStyle(color: Colors.red)),
            content: const Text('Are you sure you want to delete this item? This action cannot be undone.'),
            actions: [
              TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;

    if (!confirm) return;

    try {
      final response = await http.delete(Uri.parse('http://127.0.0.1:3000/api/restaurant/meals/$mealId'));
      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        if (mounted) {
          setState(() {
            merchantMeals.removeWhere((meal) => meal['meal_id'] == mealId);
          });
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Item deleted'), backgroundColor: Colors.green));
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.redAccent));
    }
  }

  void showFoodFormDialog({Map? existingMeal}) {
    final bool isEdit = existingMeal != null;

    final nameController = TextEditingController(text: isEdit ? existingMeal['name'] : '');
    final originalPriceController = TextEditingController(text: isEdit ? existingMeal['original_price'].toString() : '');

    String initialDiscPrice = '';
    if (isEdit && existingMeal['discounted_price'] != null) {
      if (double.parse(existingMeal['discounted_price'].toString()) != double.parse(existingMeal['original_price'].toString())) {
        initialDiscPrice = existingMeal['discounted_price'].toString();
      }
    }
    final discountedPriceController = TextEditingController(text: initialDiscPrice);
    final quantityController = TextEditingController(text: isEdit ? existingMeal['quantity'].toString() : '');

    String selectedCategory = isEdit ? (existingMeal['category'] ?? 'Food') : 'Food';
    final categories = ['Food', 'Beverage', 'Dessert'];
    XFile? selectedImage;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setStateDialog) {
          return AlertDialog(
            title: Text(isEdit ? 'Edit Surplus Item' : 'Add Surplus Item', style: const TextStyle(color: Colors.teal)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () async {
                      final ImagePicker picker = ImagePicker();
                      final XFile? image = await picker.pickImage(source: ImageSource.gallery);
                      if (image != null) {
                        setStateDialog(() => selectedImage = image);
                      }
                    },
                    child: Container(
                      height: 120,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.teal.shade200, width: 2),
                      ),
                      child: selectedImage != null
                          ? ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(selectedImage!.path, fit: BoxFit.cover))
                          : (isEdit && existingMeal['image_url'] != null)
                              ? ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network('http://127.0.0.1:3000${existingMeal['image_url']}', fit: BoxFit.cover))
                              : const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.add_a_photo, color: Colors.teal, size: 40),
                                    SizedBox(height: 8),
                                    Text('Tap to upload image', style: TextStyle(color: Colors.teal)),
                                  ],
                                ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: selectedCategory,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: categories.map((String category) {
                      return DropdownMenuItem<String>(value: category, child: Text(category));
                    }).toList(),
                    onChanged: (String? newValue) => setStateDialog(() => selectedCategory = newValue!),
                  ),
                  TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Item Name')),
                  TextField(controller: originalPriceController, decoration: const InputDecoration(labelText: 'Original Price (RM) *'), keyboardType: TextInputType.number),
                  TextField(
                    controller: discountedPriceController,
                    decoration: const InputDecoration(labelText: 'Discounted Price (RM) - Optional', hintText: 'Leave blank for no discount', hintStyle: TextStyle(fontSize: 12)),
                    keyboardType: TextInputType.number,
                  ),
                  TextField(controller: quantityController, decoration: const InputDecoration(labelText: 'Quantity *'), keyboardType: TextInputType.number),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                onPressed: () async {
                  if (nameController.text.isEmpty || originalPriceController.text.isEmpty || quantityController.text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please fill all required (*) fields')));
                    return;
                  }
                  Navigator.of(context).pop();
                  showDialog(context: context, barrierDismissible: false, builder: (context) => const Center(child: CircularProgressIndicator(color: Colors.teal)));

                  await saveFoodListing(
                    mealId: isEdit ? existingMeal['meal_id'] : null,
                    name: nameController.text,
                    origPrice: originalPriceController.text,
                    discPrice: discountedPriceController.text,
                    qty: quantityController.text,
                    category: selectedCategory,
                    imageFile: selectedImage,
                  );

                  if (context.mounted) Navigator.of(context).pop();
                },
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white),
                child: Text(isEdit ? 'Save Changes' : 'List Item'),
              ),
            ],
          );
        });
      },
    );
  }

  Future<void> saveFoodListing({
    int? mealId,
    required String name,
    required String origPrice,
    required String discPrice,
    required String qty,
    required String category,
    XFile? imageFile,
  }) async {
    try {
      final isEdit = mealId != null;
      final uri = isEdit ? 'http://127.0.0.1:3000/api/restaurant/meals/$mealId' : 'http://127.0.0.1:3000/api/restaurant/meals/add';

      var request = http.MultipartRequest(isEdit ? 'PUT' : 'POST', Uri.parse(uri));
      request.fields['restaurant_id'] = currentRestaurantId.toString();
      request.fields['name'] = name;
      request.fields['original_price'] = origPrice;
      request.fields['discounted_price'] = discPrice;
      request.fields['quantity'] = qty;
      request.fields['category'] = category;

      if (imageFile != null) {
        request.files.add(http.MultipartFile.fromBytes('image', await imageFile.readAsBytes(), filename: imageFile.name));
      }

      var streamedResponse = await request.send();
      var response = await http.Response.fromStream(streamedResponse);
      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(isEdit ? 'Item updated successfully!' : 'Item listed successfully!'), backgroundColor: Colors.green));
          fetchMerchantMeals();
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.redAccent));
    }
  }

  IconData getCategoryIcon(String? category) {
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

  Widget _buildInventoryTab() {
    return isLoading
        ? const Center(child: CircularProgressIndicator(color: Colors.teal))
        : Column(
            children: [
              Container(
                margin: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isBoxOpen ? Colors.green.shade50 : Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isBoxOpen ? Colors.green.shade400 : Colors.orange.shade300,
                    width: 1.2,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isBoxOpen ? Icons.timer : Icons.schedule,
                      color: isBoxOpen ? Colors.green.shade700 : Colors.deepOrange,
                      size: 26,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'Mystery Box Window: ',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              Text(
                                '${_formatDisplayTime(boxStartTime)} - ${_formatDisplayTime(boxEndTime)}',
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isBoxOpen
                                ? 'LIVE NOW • Customers can rescue Mystery Boxes'
                                : 'CLOSED • Waiting for scheduled clearance window',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isBoxOpen ? Colors.green.shade800 : Colors.deepOrange.shade800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: merchantMeals.isEmpty
                    ? const Center(child: Text('No active listings.', style: TextStyle(fontSize: 16)))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                        itemCount: merchantMeals.length,
                        itemBuilder: (context, index) {
                          final meal = merchantMeals[index];
                          final category = meal['category'] ?? 'Food';
                          final imageUrl = meal['image_url'];

                          final bool hasDiscount = meal['original_price'].toString() != meal['discounted_price'].toString();

                          return Card(
                            elevation: 3,
                            margin: const EdgeInsets.only(bottom: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => showFoodFormDialog(existingMeal: meal),
                              child: Padding(
                                padding: const EdgeInsets.all(8.0),
                                child: Row(
                                  children: [
                                    imageUrl != null && imageUrl.isNotEmpty
                                        ? ClipRRect(
                                            borderRadius: BorderRadius.circular(8),
                                            child: Image.network('http://127.0.0.1:3000$imageUrl', width: 60, height: 60, fit: BoxFit.cover),
                                          )
                                        : CircleAvatar(
                                            radius: 30,
                                            backgroundColor: meal['quantity'] > 0 ? Colors.teal.shade100 : Colors.grey.shade300,
                                            child: Icon(getCategoryIcon(category), color: meal['quantity'] > 0 ? Colors.teal : Colors.grey),
                                          ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(meal['name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              if (hasDiscount)
                                                Text('RM ${meal['original_price']} ', style: const TextStyle(decoration: TextDecoration.lineThrough, color: Colors.grey, fontSize: 12)),
                                              Text('RM ${meal['discounted_price']}', style: TextStyle(color: hasDiscount ? Colors.deepOrange : Colors.teal, fontWeight: FontWeight.bold)),
                                              const SizedBox(width: 8),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(color: Colors.grey.shade200, borderRadius: BorderRadius.circular(4)),
                                                child: Text(category, style: const TextStyle(fontSize: 10, color: Colors.black54)),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(color: meal['quantity'] > 0 ? Colors.teal.shade100 : Colors.red.shade100, borderRadius: BorderRadius.circular(8)),
                                          child: Text('${meal['quantity']} left', style: TextStyle(color: meal['quantity'] > 0 ? Colors.teal : Colors.red, fontWeight: FontWeight.bold, fontSize: 12)),
                                        ),
                                        const SizedBox(height: 8),
                                        IconButton(
                                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 26),
                                          onPressed: () {
                                            Future.microtask(() => deleteFoodItem(meal['meal_id']));
                                          },
                                          constraints: const BoxConstraints(),
                                          padding: const EdgeInsets.all(4),
                                          tooltip: 'Delete Item',
                                        ),
                                      ],
                                    )
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
  }

  Widget _buildOrdersTab() {
    final groupedOrders = _groupMerchantOrders(merchantOrders);

    return groupedOrders.isEmpty
        ? const Center(child: Text('No orders yet.', style: TextStyle(fontSize: 16)))
        : RefreshIndicator(
            color: Colors.teal,
            onRefresh: () => fetchMerchantOrders(),
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: groupedOrders.length,
              itemBuilder: (context, index) {
                final group = groupedOrders[index];
                final items = (group['items'] ?? []) as Iterable;
                final String status = (group['status'] ?? 'Processing').toString();
                final bool isPending = status == 'Pending Pickup';
                final double totalAmount = double.tryParse(group['total_amount']?.toString() ?? '0') ?? 0.0;

                final String cardTitle = items.length > 1
                    ? 'Mystery Box Combo (${items.length} items)'
                    : (items.isNotEmpty ? (items.first['meal_name'] ?? 'Mystery Item').toString() : 'Mystery Item');

                final String itemsListText = items.map((e) => (e['meal_name'] ?? '').toString()).join(' + ');

                return Card(
                  elevation: 3,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: isPending ? Colors.orange.shade300 : Colors.transparent, width: 1.5),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _showMerchantOrderDetails(group),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(cardTitle, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isPending ? Colors.orange.shade100 : Colors.green.shade100,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  status,
                                  style: TextStyle(
                                    color: isPending ? Colors.orange.shade800 : Colors.green.shade800,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (items.length > 1) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Items: $itemsListText',
                              style: const TextStyle(color: Colors.black87, fontSize: 13, fontWeight: FontWeight.w500),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text('Customer: ${group['customer_name'] ?? 'Unknown'}', style: const TextStyle(color: Colors.grey)),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'RM ${totalAmount.toStringAsFixed(2)}',
                                style: const TextStyle(fontSize: 18, color: Colors.teal, fontWeight: FontWeight.bold),
                              ),
                              if (isPending)
                                ElevatedButton.icon(
                                  onPressed: () => showVerifyPickupDialog(group['representative_order_id'], items.length),
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white),
                                  icon: const Icon(Icons.qr_code_scanner, size: 18),
                                  label: const Text('Verify Code'),
                                )
                              else
                                const Row(
                                  children: [
                                    Text('View Details', style: TextStyle(color: Colors.grey, fontSize: 12)),
                                    Icon(Icons.chevron_right, color: Colors.grey, size: 18),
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
          );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _currentIndex == 0 ? 'Surplus Inventory' : 'Customer Orders',
          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        backgroundColor: Colors.teal,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          Link(
            uri: Uri.parse(_merchantFeedbackResponsesUrl),
            target: LinkTarget.blank,
            builder: (context, followLink) {
              return IconButton(
                icon: const Icon(Icons.rate_review_outlined, color: Colors.white),
                tooltip: 'View Customer Feedback',
                onPressed: followLink,
              );
            },
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: _currentIndex == 0 ? _buildInventoryTab() : _buildOrdersTab(),
      floatingActionButton: _currentIndex == 0
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton(
                  heroTag: null,
                  onPressed: showEditBoxTimerDialog,
                  backgroundColor: Colors.deepOrange,
                  foregroundColor: Colors.white,
                  tooltip: 'Edit Mystery Box Timer',
                  child: const Icon(Icons.timer),
                ),
                const SizedBox(width: 12),
                FloatingActionButton(
                  heroTag: null,
                  onPressed: () => showFoodFormDialog(),
                  backgroundColor: Colors.teal,
                  foregroundColor: Colors.white,
                  tooltip: 'Add Surplus Item',
                  child: const Icon(Icons.add),
                ),
              ],
            )
          : null,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        selectedItemColor: Colors.teal,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
            if (index == 1) fetchMerchantOrders();
          });
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.inventory), label: 'Inventory'),
          BottomNavigationBarItem(icon: Icon(Icons.receipt_long), label: 'Orders'),
        ],
      ),
    );
  }
}