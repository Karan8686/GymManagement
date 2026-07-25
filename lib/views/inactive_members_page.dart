import 'package:flutter/material.dart';
import 'package:expressive_refresh/expressive_refresh.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as legacy_provider;
import '../viewmodels/member_viewmodel.dart';
import '../models/member.dart';
import 'package:intl/intl.dart';
import '../utils/sharing_utils.dart';

class InactiveMembersPage extends ConsumerStatefulWidget {
  const InactiveMembersPage({super.key});

  @override
  ConsumerState<InactiveMembersPage> createState() => _InactiveMembersPageState();
}

class _InactiveMembersPageState extends ConsumerState<InactiveMembersPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // FIXED: Date formatter using M/d/yyyy format (11/16/2025)
  static final DateFormat _dateFormatter = DateFormat('M/d/yyyy');


// Collapsible state
final Set<String> _expandedMemberIds = {};

@override
void initState() {
  super.initState();
 
}


 
  
  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
  String? _convertToDirectImageUrl(String? input) {
  if (input == null || input.isEmpty) return null;
  if (input.startsWith('https://drive.google.com/uc?')) return input;
  final match = RegExp(r'https?://drive\.google\.com/file/d/([a-zA-Z0-9_-]+)').firstMatch(input);
  if (match != null) {
    return 'https://drive.google.com/uc?export=view&id=${match.group(1)}';
  }
  if (RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(input) && input.length > 10) {
    return 'https://drive.google.com/uc?export=view&id=$input';
  }
  if (input.startsWith('http')) return input;
  return null;
}

  Future<void> _showPaymentDialog(BuildContext context, Member member) async {
    final amountController = TextEditingController(
      text: member.membershipFees.toStringAsFixed(0),
    );
    final monthsController = TextEditingController(
      text: member.data['Months']?.toString() ?? '1',
    );

    // Flag to prevent multiple clicks
    bool isUpdating = false;
    bool markAsPaid = true;
    DateTime selectedPaymentDate = DateTime.now();

    // FIXED: Set start date to member's current expiry date + 1 day (new cycle starts day after expiry)
    DateTime selectedStartDate = member.membershipExpiryDate != null 
        ? member.membershipExpiryDate!.add(const Duration(days: 1))
        : DateTime.now();
    
    // Calculate new expiry date based on months (using 29 days per month: 6th to 5th next month)
    final defaultMonths = int.tryParse(member.data['Months']?.toString() ?? '1') ?? 1;
    DateTime selectedExpiryDate = selectedStartDate.add(Duration(days: defaultMonths * 29));

    final feeCols = [
      'Weight_Month',
      'Weight_Quarterly',
      'Weight_HalfYear',
      'Weight_Yearly',
      'Cardio_Weight_Month',
      'Cardio_Weight_Quarterly',
      'Cardio_Weight_HalfYear',
      'Cardio_Weight_Yearly'
    ];

    String? selectedFeeCol = feeCols.firstWhere(
      (col) => member.data.containsKey(col) && member.data[col]?.toString().isNotEmpty == true,
      orElse: () => feeCols.first,
    );

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return PopScope(
          canPop: true,
          onPopInvokedWithResult: (didPop, result) {
            FocusManager.instance.primaryFocus?.unfocus();
          },
          child: StatefulBuilder(
            builder: (builderContext, setDialogState) {
              return AlertDialog(
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Renew Membership',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      member.name,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                content: GestureDetector(
                  onTap: () {
                    // Dismiss keyboard when tapping outside text fields
                    FocusManager.instance.primaryFocus?.unfocus();
                  },
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildLabel('Select Fee Column'),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          value: selectedFeeCol,
                          decoration: _inputDecoration(),
                          items: feeCols
                              .map((col) => DropdownMenuItem(
                                    value: col,
                                    child: Text(col),
                                  ))
                              .toList(),
                          onChanged: (value) {
                            if (value != null) {
                              setDialogState(() => selectedFeeCol = value);
                            }
                          },
                        ),
                        const SizedBox(height: 16),
                        _buildLabel('Fee Amount'),
                        const SizedBox(height: 8),
                        TextField(
                          controller: amountController,
                          decoration: _inputDecoration(
                            hintText: 'Enter amount',
                            prefixIcon: const Icon(Icons.currency_rupee, size: 20),
                          ),
                          keyboardType: TextInputType.number,
                          style: const TextStyle(fontSize: 15),
                        ),
                        const SizedBox(height: 16),
                        _buildLabel('Months'),
                        const SizedBox(height: 8),
                        TextField(
                          controller: monthsController,
                          decoration: _inputDecoration(
                            hintText: 'Enter number of months',
                            prefixIcon: const Icon(Icons.calendar_month, size: 20),
                          ),
                          keyboardType: TextInputType.number,
                          style: const TextStyle(fontSize: 15),
                          onChanged: (value) {
                            // Auto-calculate expiry date when months change (29 days per month)
                            final months = int.tryParse(value) ?? 0;
                            if (months > 0) {
                              setDialogState(() {
                                selectedExpiryDate = selectedStartDate.add(Duration(days: months * 29));
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Checkbox(
                              value: markAsPaid,
                              onChanged: (value) {
                                setDialogState(() {
                                  markAsPaid = value ?? true;
                                });
                              },
                              activeColor: Colors.black87,
                            ),
                            const Text(
                              'Mark as Paid',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        if (markAsPaid) ...[
                          const SizedBox(height: 12),
                          _buildDatePickerField(
                            'Payment Date',
                            selectedPaymentDate,
                            Icons.payment_outlined,
                            () async {
                              FocusManager.instance.primaryFocus?.unfocus();
                              await Future.delayed(const Duration(milliseconds: 100));
                              if (!builderContext.mounted) return;
                              final date = await showDatePicker(
                                context: builderContext,
                                initialDate: selectedPaymentDate,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2030),
                              );
                              if (date != null && builderContext.mounted) {
                                setDialogState(() => selectedPaymentDate = date);
                              }
                            },
                          ),
                        ],
                        const SizedBox(height: 16),
                        _buildLabel('Membership Period'),
                        const SizedBox(height: 4),
                        Text(
                          'New membership starts the day after old expiry date (29 days per month: 6th to 5th)',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[500],
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildDatePickerField(
                          'Start Date (Day After Old Expiry)',
                          selectedStartDate,
                          Icons.start,
                          () async {
                            // Dismiss keyboard before showing date picker
                            FocusManager.instance.primaryFocus?.unfocus();
                            await Future.delayed(const Duration(milliseconds: 100));
                            
                            if (!builderContext.mounted) return;
                            
                            final date = await showDatePicker(
                              context: builderContext,
                              initialDate: selectedStartDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2030),
                            );
                            if (date != null && builderContext.mounted) {
                              setDialogState(() {
                                selectedStartDate = date;
                                // Auto-recalculate expiry date when start date changes (29 days per month)
                                final months = int.tryParse(monthsController.text) ?? 1;
                                selectedExpiryDate = selectedStartDate.add(Duration(days: months * 29));
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        _buildDatePickerField(
                          'New Expiry Date',
                          selectedExpiryDate,
                          Icons.event_busy,
                          () async {
                            // Dismiss keyboard before showing date picker
                            FocusManager.instance.primaryFocus?.unfocus();
                            await Future.delayed(const Duration(milliseconds: 100));
                            
                            if (!builderContext.mounted) return;
                            
                            final expiryFirstDate = selectedStartDate.isBefore(DateTime(2020)) ? DateTime(2020) : selectedStartDate;
                            final date = await showDatePicker(
                              context: builderContext,
                              initialDate: selectedExpiryDate.isBefore(expiryFirstDate) ? expiryFirstDate : selectedExpiryDate,
                              firstDate: expiryFirstDate,
                              lastDate: DateTime(2030),
                            );
                            if (date != null && builderContext.mounted) {
                              setDialogState(() => selectedExpiryDate = date);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                actionsPadding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                actions: [
                  TextButton(
                    onPressed: () async {
                      // FIXED: Properly dismiss keyboard and close dialog
                      FocusManager.instance.primaryFocus?.unfocus();
                      // Wait for keyboard to dismiss
                      await Future.delayed(const Duration(milliseconds: 100));
                      if (dialogContext.mounted) {
                        Navigator.of(dialogContext).pop(false);
                      }
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: Colors.black87, fontSize: 15),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isUpdating ? Colors.grey[400] : Colors.black87,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      disabledBackgroundColor: Colors.grey[400],
                      disabledForegroundColor: Colors.white70,
                    ),
                    onPressed: isUpdating ? null : () async {
                      // FIXED: Dismiss keyboard first
                      FocusManager.instance.primaryFocus?.unfocus();
                      
                      if (amountController.text.isEmpty) {
                        _showSnackBar(
                          builderContext,
                          'Please enter the amount',
                          isError: true,
                        );
                        return;
                      }

                      // Set updating flag
                      setDialogState(() => isUpdating = true);

                      try {
                        final updatedData = Map<String, dynamic>.from(member.data);

                        if (selectedFeeCol != null && selectedFeeCol!.isNotEmpty) {
                          updatedData[selectedFeeCol!] = amountController.text;
                        }

                        if (monthsController.text.isNotEmpty) {
                          updatedData['Months'] = monthsController.text;
                        }

                        // FIXED: Use M/d/yyyy format (11/16/2025, NOT 16/11/2025 or 16-11-2025)
                        updatedData['Start_Date'] = 
                            _dateFormatter.format(selectedStartDate);
                        updatedData['Expiery Date'] = 
                            _dateFormatter.format(selectedExpiryDate);
                        if (markAsPaid) {
                          updatedData['Payment_Date'] = 
                              _dateFormatter.format(selectedPaymentDate);
                        } else {
                          updatedData['Payment_Date'] = '';
                        }

                        debugPrint('✅ Updating member with data: $updatedData');
                        debugPrint('   Start_Date: ${updatedData['Start_Date']}');
                        debugPrint('   Expiery Date: ${updatedData['Expiery Date']}');
                        debugPrint('   Payment_Date: ${updatedData['Payment_Date']}');

                        final updatedMember = member.copyWith(
                          rawData: updatedData,
                          joiningDate: selectedStartDate,
                          membershipExpiryDate: selectedExpiryDate,
                          paymentDate: markAsPaid ? selectedPaymentDate : null,
                          clearPaymentDate: !markAsPaid,
                        );
                        final viewModel = legacy_provider.Provider.of<MemberViewModel>(
                          builderContext,
                          listen: false,
                        );

                        await viewModel.updateMember(updatedMember);

                        if (builderContext.mounted) {
                          // Wait for update to complete
                          await Future.delayed(const Duration(milliseconds: 100));
                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop(true);
                          }
                        }
                      } catch (e) {
                        debugPrint('❌ Error updating member: $e');
                        // Reset updating flag on error
                        if (builderContext.mounted) {
                          setDialogState(() => isUpdating = false);
                          _showSnackBar(
                            builderContext,
                            'Error: $e',
                            isError: true,
                          );
                        }
                      }
                    },
                    child: isUpdating 
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Text('Renew'),
                  ),
                ],
              );
            },
          ),
        );
      },
    );

    amountController.dispose();
    monthsController.dispose();

    if (result == true && mounted) {
  _showSnackBar(context, 'Membership renewed successfully');
  final viewModel = legacy_provider.Provider.of<MemberViewModel>(context, listen: false);
  await viewModel.reloadMembers();
}
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Colors.grey[700],
      ),
    );
  }

  InputDecoration _inputDecoration({String? hintText, Widget? prefixIcon}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(fontSize: 14, color: Colors.grey[400]),
      prefixIcon: prefixIcon,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.grey[300]!),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.grey[300]!),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Colors.black87, width: 2),
      ),
      filled: true,
      fillColor: Colors.grey[50],
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    );
  }

  Widget _buildDatePickerField(
    String label,
    DateTime date,
    IconData icon,
    VoidCallback onTap,
  ) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey[300]!),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: Colors.grey[600]),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      // FIXED: Display in M/d/yyyy format (11/16/2025)
                      _dateFormatter.format(date),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: Colors.grey[500],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSnackBar(BuildContext context, String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  List<Member> _getInactiveMembers(List<Member> members) {
    final now = DateTime.now();
    
    // Filter inactive members - only those expired 90+ days ago
    final inactive = members.where((member) {
      // Check if member has expiry date
      if (member.membershipExpiryDate == null) {
        return false; // Exclude members with no expiry date
      }
      
      // Calculate days since expiry
      final daysSinceExpiry = now.difference(member.membershipExpiryDate!).inDays;
      
      // Only include if expired 90 or more days ago
      return daysSinceExpiry >= 90;
    }).toList();

    // Sort by days inactive (most inactive first)
    inactive.sort((a, b) {
      final aDays = now.difference(a.membershipExpiryDate!).inDays;
      final bDays = now.difference(b.membershipExpiryDate!).inDays;
      return bDays.compareTo(aDays); // Most inactive first
    });

    return inactive;
  }

  List<Member> _filterBySearch(List<Member> members) {
    if (_searchQuery.isEmpty) return members;
    
    final query = _searchQuery.toLowerCase();
    return members.where((member) {
      return member.name.toLowerCase().contains(query) ||
             member.contactNumber.contains(query);
    }).toList();
  }

  String _getFormattedDate(Member member) {
    // Use member.membershipExpiryDate directly (same as home page)
    if (member.membershipExpiryDate != null) {
      return DateFormat('dd MMM yyyy').format(member.membershipExpiryDate!);
    }
    return 'N/A';
  }

  int? _getDaysInactive(Member member) {
    // Use member.membershipExpiryDate directly (same as home page)
    if (member.membershipExpiryDate != null) {
      return DateTime.now().difference(member.membershipExpiryDate!).inDays;
    }
    return null;
  }

  // Get plan name from fee columns (same as analytics page)
  String _getPlanName(Member member) {
    final feeCols = [
      'Weight_Month',
      'Weight_Quarterly',
      'Weight_HalfYear',
      'Weight_Yearly',
      'Cardio_Weight_Month',
      'Cardio_Weight_Quarterly',
      'Cardio_Weight_HalfYear',
      'Cardio_Weight_Yearly'
    ];
    
    for (var col in feeCols) {
      if (member.data.containsKey(col) && 
          member.data[col]?.toString().isNotEmpty == true &&
          member.data[col]?.toString() != '0') {
        return col;
      }
    }
    return 'N/A';
  }
  Widget _buildMemberCard(BuildContext context, Member member) {
  final daysInactive = _getDaysInactive(member);
  final planName = _getPlanName(member);
  final isExpanded = _expandedMemberIds.contains(member.id);

  // Get image
  final rawInput = member.data['Image']?.toString().trim();
  final imageUrl = _convertToDirectImageUrl(rawInput);

  return Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 🔽 Collapsed header (tappable, no arrow)
          InkWell(
            onTap: () {
              setState(() {
                if (isExpanded) {
                  _expandedMemberIds.remove(member.id);
                } else {
                  _expandedMemberIds.add(member.id);
                }
              });
            },
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  // Avatar with image or fallback
                  SizedBox(
                    width: 80,
                    height: 80,
                    child: ClipOval(
                      child: imageUrl != null
                          ? Image.network(
                              imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stack) => Container(
                                color: Colors.orange[50],
                                child: Center(
                                  child: Text(
                                    member.name.isNotEmpty
                                        ? member.name[0].toUpperCase()
                                        : '?',
                                    style: TextStyle(
                                      color: Colors.orange[700],
                                      fontWeight: FontWeight.w600,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          : Container(
                              color: Colors.orange[50],
                              child: Center(
                                child: Text(
                                  member.name.isNotEmpty
                                      ? member.name[0].toUpperCase()
                                      : '?',
                                  style: TextStyle(
                                    color: Colors.orange[700],
                                    fontWeight: FontWeight.w600,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          member.name,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Plan: $planName',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey[600],
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Inactive: ${daysInactive != null ? '$daysInactive days' : 'N/A'}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Colors.orange[700],
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Action icons (keep WhatsApp + Renew)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.refresh, size: 20),
                        color: Colors.black54,
                        tooltip: 'Renew Membership',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => _showPaymentDialog(context, member),
                      ),
                      const SizedBox(width: 8),
                      if (member.contactNumber.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.chat, size: 20),
                          color: Colors.green[700],
                          tooltip: 'Send WhatsApp',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => SharingUtils.sendWhatsApp(context, member),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
  
          // 🔽 Expanded content
          if (isExpanded) ...[
            const SizedBox(height: 12),
            Divider(color: Colors.grey[300], height: 1),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _buildInfoItem(
                          'Membership Fee',
                          '₹${member.membershipFees.toStringAsFixed(0)}',
                          Colors.black87,
                        ),
                      ),
                      Expanded(
                        child: _buildInfoItem(
                          'Days Inactive',
                          daysInactive != null ? '$daysInactive days' : 'N/A',
                          Colors.orange[700]!,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _buildInfoItem(
                          'Expired On',
                          _getFormattedDate(member),
                          Colors.red[700]!,
                        ),
                      ),
                      Expanded(
                        child: _buildInfoItem(
                          'Contact',
                          member.contactNumber.isNotEmpty
                              ? member.contactNumber
                              : 'N/A',
                          Colors.grey[700]!,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Inactive Members'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: Colors.grey[100]),
        ),
      ),
      body: legacy_provider.Consumer<MemberViewModel>(
  builder: (context, viewModel, child) {
    if (viewModel.isLoading && viewModel.members.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (viewModel.error != null && viewModel.members.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 64, color: Colors.red[400]),
              const SizedBox(height: 16),
              Text(
                'Error loading data',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.grey[800]),
              ),
              const SizedBox(height: 8),
              Text(
                viewModel.error!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      );
    }

    final allMembers = viewModel.members;
    if (allMembers.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.people_outline, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text('No members found', style: TextStyle(fontSize: 16, color: Colors.grey[600])),
          ],
        ),
      );
    }

    var inactiveMembers = _getInactiveMembers(allMembers);
    inactiveMembers = _filterBySearch(inactiveMembers);

    return Column(
      children: [
        // 🔍 Search Bar
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: SearchBar(
            controller: _searchController,
            hintText: 'Search by name or phone...',
            hintStyle: WidgetStateProperty.all(
              TextStyle(fontSize: 14, color: Colors.grey[500]),
            ),
            textStyle: WidgetStateProperty.all(
              const TextStyle(fontSize: 14, color: Colors.black87),
            ),
            leading: Icon(Icons.search, size: 20, color: Colors.grey[600]),
            trailing: _searchQuery.isNotEmpty
                ? [
                    IconButton(
                      icon: Icon(Icons.clear, size: 20, color: Colors.grey[600]),
                      onPressed: () {
                        setState(() {
                          _searchController.clear();
                          _searchQuery = '';
                        });
                      },
                    )
                  ]
                : null,
            elevation: WidgetStateProperty.all(0),
            backgroundColor: WidgetStateProperty.all(Colors.grey[100]),
            shape: WidgetStateProperty.all(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
            ),
            padding: WidgetStateProperty.all(
              const EdgeInsets.symmetric(horizontal: 12),
            ),
            constraints: const BoxConstraints(
              minHeight: 44,
              maxHeight: 44,
            ),
            onChanged: (value) {
              setState(() => _searchQuery = value);
            },
          ),
        ),

        // 📊 Info Banner
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.orange[50],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.orange[200]!),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.block_outlined, color: Colors.orange[700], size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Inactive Members: ${inactiveMembers.length}',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.orange[900],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Members inactive for 90+ days',
                  style: TextStyle(fontSize: 13, color: Colors.orange[700]),
                ),
              ],
            ),
          ),
        ),

        // 📋 List
        Expanded(
          child: ExpressiveRefreshIndicator(
            color: Theme.of(context).colorScheme.primary,
            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            onRefresh: () async {
              await viewModel.reloadMembers();
            },
            child: inactiveMembers.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _searchQuery.isNotEmpty
                              ? Icons.search_off
                              : Icons.check_circle_outline,
                          size: 64,
                          color: Colors.grey[400],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _searchQuery.isNotEmpty
                              ? 'No inactive members found'
                              : 'No members inactive for 90+ days',
                          style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: inactiveMembers.length,
                    itemBuilder: (context, index) {
                      return _buildMemberCard(context, inactiveMembers[index]);
                    },
                  ),
          ),
        ),
      ],
    );
  },
),
    );
  }

  Widget _buildInfoItem(String label, String value, Color valueColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[600],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}