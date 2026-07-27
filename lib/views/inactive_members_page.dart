import 'package:flutter/material.dart';
import 'package:expressive_refresh/expressive_refresh.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as legacy_provider;
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../viewmodels/member_viewmodel.dart';
import '../models/member.dart';
import 'package:intl/intl.dart';
import '../utils/sharing_utils.dart';
import 'renewal_page.dart';

class InactiveMembersPage extends ConsumerStatefulWidget {
  const InactiveMembersPage({super.key});

  @override
  ConsumerState<InactiveMembersPage> createState() => _InactiveMembersPageState();
}

class _InactiveMembersPageState extends ConsumerState<InactiveMembersPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  static final DateFormat _dateFormatter = DateFormat('M/d/yyyy');
  final Set<String> _expandedMemberIds = {};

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
    final renewalResult = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RenewalPage(member: member),
      ),
    );
    if (renewalResult == true && context.mounted) {
      _showSnackBar(context, 'Membership renewed successfully');
      final viewModel = legacy_provider.Provider.of<MemberViewModel>(context, listen: false);
      await viewModel.reloadMembers();
    }
    return;

    final amountController = TextEditingController(
      text: member.membershipFees.toStringAsFixed(0),
    );
    final monthsController = TextEditingController(
      text: member.data['Months']?.toString() ?? '1',
    );

    bool isUpdating = false;
    bool markAsPaid = true;
    DateTime selectedPaymentDate = DateTime.now();

    DateTime selectedStartDate = member.membershipExpiryDate != null 
        ? member.membershipExpiryDate!.add(const Duration(days: 1))
        : DateTime.now();
    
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
                title: Text(
                  'RENEW MEMBERSHIP',
                  style: GoogleFonts.anton(letterSpacing: 1.5),
                ),
                content: GestureDetector(
                  onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          member.name.toUpperCase(),
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 14.sp,
                            color: const Color(0xFFC3F400),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 16.h),
                        _buildLabel('SELECT FEE COLUMN'),
                        SizedBox(height: 6.h),
                        DropdownButtonFormField<String>(
                          value: selectedFeeCol,
                          dropdownColor: const Color(0xFF131313),
                          decoration: _inputDecoration(),
                          items: feeCols
                              .map((col) => DropdownMenuItem(
                                    value: col,
                                    child: Text(col, style: TextStyle(fontSize: 13.sp)),
                                  ))
                              .toList(),
                          onChanged: (value) {
                            if (value != null) {
                              setDialogState(() => selectedFeeCol = value);
                            }
                          },
                        ),
                        SizedBox(height: 16.h),
                        _buildLabel('FEE AMOUNT'),
                        SizedBox(height: 6.h),
                        TextField(
                          controller: amountController,
                          decoration: _inputDecoration(
                            hintText: 'Enter amount',
                            prefixIcon: Icon(Icons.currency_rupee, size: 18.w, color: const Color(0xFF8E9379)),
                          ),
                          keyboardType: TextInputType.number,
                          style: GoogleFonts.jetBrainsMono(fontSize: 13.sp, color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: 16.h),
                        _buildLabel('MONTHS'),
                        SizedBox(height: 6.h),
                        TextField(
                          controller: monthsController,
                          decoration: _inputDecoration(
                            hintText: 'Enter number of months',
                            prefixIcon: Icon(Icons.calendar_month, size: 18.w, color: const Color(0xFF8E9379)),
                          ),
                          keyboardType: TextInputType.number,
                          style: GoogleFonts.jetBrainsMono(fontSize: 13.sp, color: Colors.white, fontWeight: FontWeight.bold),
                          onChanged: (value) {
                            final months = int.tryParse(value) ?? 0;
                            if (months > 0) {
                              setDialogState(() {
                                selectedExpiryDate = selectedStartDate.add(Duration(days: months * 29));
                              });
                            }
                          },
                        ),
                        SizedBox(height: 16.h),
                        Row(
                          children: [
                            Checkbox(
                              value: markAsPaid,
                              onChanged: (value) {
                                setDialogState(() {
                                  markAsPaid = value ?? true;
                                });
                              },
                              activeColor: const Color(0xFFC3F400),
                              checkColor: const Color(0xFF161E00),
                            ),
                            Text(
                              'Mark as Paid',
                              style: TextStyle(
                                fontSize: 13.sp,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        if (markAsPaid) ...[
                          SizedBox(height: 12.h),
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
                        SizedBox(height: 16.h),
                        _buildLabel('MEMBERSHIP PERIOD'),
                        SizedBox(height: 4.h),
                        Text(
                          'Starts day after old expiry date.',
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: const Color(0xFF8E9379),
                          ),
                        ),
                        SizedBox(height: 8.h),
                        _buildDatePickerField(
                          'Start Date',
                          selectedStartDate,
                          Icons.start,
                          () async {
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
                                final months = int.tryParse(monthsController.text) ?? 1;
                                selectedExpiryDate = selectedStartDate.add(Duration(days: months * 29));
                              });
                            }
                          },
                        ),
                        SizedBox(height: 12.h),
                        _buildDatePickerField(
                          'Expiry Date',
                          selectedExpiryDate,
                          Icons.event_busy,
                          () async {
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
                actions: [
                  TextButton(
                    onPressed: () async {
                      FocusManager.instance.primaryFocus?.unfocus();
                      await Future.delayed(const Duration(milliseconds: 100));
                      if (dialogContext.mounted) {
                        Navigator.of(dialogContext).pop(false);
                      }
                    },
                    child: Text(
                      'CANCEL',
                      style: GoogleFonts.anton(color: Colors.white70, fontSize: 14.sp),
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isUpdating ? Colors.grey[800] : const Color(0xFFC3F400),
                      foregroundColor: const Color(0xFF161E00),
                      padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 10.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4.w),
                      ),
                    ),
                    onPressed: isUpdating ? null : () async {
                      FocusManager.instance.primaryFocus?.unfocus();
                      if (amountController.text.isEmpty) {
                        _showSnackBar(builderContext, 'Please enter the amount', isError: true);
                        return;
                      }
                      setDialogState(() => isUpdating = true);

                      try {
                        final updatedData = Map<String, dynamic>.from(member.data);
                        if (selectedFeeCol != null && selectedFeeCol!.isNotEmpty) {
                          updatedData[selectedFeeCol!] = amountController.text;
                        }
                        if (monthsController.text.isNotEmpty) {
                          updatedData['Months'] = monthsController.text;
                        }
                        updatedData['Start_Date'] = _dateFormatter.format(selectedStartDate);
                        updatedData['Expiery Date'] = _dateFormatter.format(selectedExpiryDate);
                        if (markAsPaid) {
                          updatedData['Payment_Date'] = _dateFormatter.format(selectedPaymentDate);
                        } else {
                          updatedData['Payment_Date'] = '';
                        }

                        final updatedMember = member.copyWith(
                          rawData: updatedData,
                          joiningDate: selectedStartDate,
                          membershipExpiryDate: selectedExpiryDate,
                          paymentDate: markAsPaid ? selectedPaymentDate : null,
                          clearPaymentDate: !markAsPaid,
                        );

                        final viewModel = legacy_provider.Provider.of<MemberViewModel>(builderContext, listen: false);
                        await viewModel.updateMember(updatedMember);

                        if (builderContext.mounted) {
                          await Future.delayed(const Duration(milliseconds: 100));
                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop(true);
                          }
                        }
                      } catch (e) {
                        if (builderContext.mounted) {
                          setDialogState(() => isUpdating = false);
                          _showSnackBar(builderContext, 'Error: $e', isError: true);
                        }
                      }
                    },
                    child: isUpdating 
                        ? SizedBox(
                            width: 16.w,
                            height: 16.w,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF161E00)),
                            ),
                          )
                        : Text('RENEW', style: GoogleFonts.anton(fontSize: 14.sp)),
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

  void _showSnackBar(BuildContext context, String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : const Color(0xFFC3F400),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  List<Member> _getInactiveMembers(List<Member> members) {
    final now = DateTime.now();
    final inactive = members.where((member) {
      if (member.membershipExpiryDate == null) return false;
      final daysSinceExpiry = now.difference(member.membershipExpiryDate!).inDays;
      return daysSinceExpiry >= 90;
    }).toList();

    inactive.sort((a, b) {
      final aDays = now.difference(a.membershipExpiryDate!).inDays;
      final bDays = now.difference(b.membershipExpiryDate!).inDays;
      return bDays.compareTo(aDays);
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
    if (member.membershipExpiryDate != null) {
      return DateFormat('d MMM yyyy').format(member.membershipExpiryDate!).toUpperCase();
    }
    return 'N/A';
  }

  int? _getDaysInactive(Member member) {
    if (member.membershipExpiryDate != null) {
      return DateTime.now().difference(member.membershipExpiryDate!).inDays;
    }
    return null;
  }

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

  Widget _buildInitialsAvatar(String name) {
    final initials = name.split(' ').map((e) => e.isNotEmpty ? e[0] : '').take(2).join().toUpperCase();
    return Container(
      color: const Color(0xFF3A1F1F),
      child: Center(
        child: Text(
          initials.isNotEmpty ? initials : '?',
          style: GoogleFonts.anton(
            fontSize: 18.sp,
            color: const Color(0xFFFFA5A5),
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }

  Widget _buildMemberCard(BuildContext context, Member member) {
    final daysInactive = _getDaysInactive(member);
    final planName = _getPlanName(member);
    final isExpanded = _expandedMemberIds.contains(member.id);

    final rawInput = member.data['Image']?.toString().trim();
    final imageUrl = _convertToDirectImageUrl(rawInput);
    final srNo = member.data['Sr_No']?.toString() ?? member.id;

    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        border: Border.all(color: Colors.white.withOpacity(0.08), width: 1),
        borderRadius: BorderRadius.circular(8.w),
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
                padding: EdgeInsets.all(16.w),
                child: Row(
                  children: [
                    // Avatar
                    Container(
                      width: 48.w,
                      height: 48.w,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4.w),
                        border: Border.all(color: Colors.white.withOpacity(0.1), width: 1),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3.w),
                        child: imageUrl != null
                            ? CachedNetworkImage(
                                imageUrl: imageUrl,
                                fit: BoxFit.cover,
                                placeholder: (context, url) => _buildInitialsAvatar(member.name),
                                errorWidget: (context, url, error) => _buildInitialsAvatar(member.name),
                              )
                            : _buildInitialsAvatar(member.name),
                      ),
                    ),
                    SizedBox(width: 12.w),
                    // Name & Details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            member.name.toUpperCase(),
                            style: GoogleFonts.anton(
                              textStyle: TextStyle(
                                fontSize: 16.sp,
                                color: Colors.white,
                                letterSpacing: 0.5,
                                height: 1.2,
                              ),
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            'ID: $srNo',
                            style: GoogleFonts.jetBrainsMono(
                              textStyle: TextStyle(
                                fontSize: 11.sp,
                                color: const Color(0xFFC4C9AC),
                              ),
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            'INACTIVE: ${daysInactive != null ? '$daysInactive Days' : 'N/A'}'.toUpperCase(),
                            style: GoogleFonts.jetBrainsMono(
                              textStyle: TextStyle(
                                fontSize: 10.sp,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFFFFA5A5),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Actions row
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(Icons.sync, size: 20.w, color: const Color(0xFFC3F400)),
                          tooltip: 'Renew Membership',
                          onPressed: () => _showPaymentDialog(context, member),
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xFFC3F400).withOpacity(0.1),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4.w),
                            ),
                          ),
                        ),
                        if (member.contactNumber.isNotEmpty) ...[
                          SizedBox(width: 8.w),
                          IconButton(
                            icon: Icon(Icons.chat_bubble_outline, size: 20.w, color: const Color(0xFF25D366)),
                            tooltip: 'Send WhatsApp',
                            onPressed: () => SharingUtils.sendWhatsApp(context, member),
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xFF25D366).withOpacity(0.1),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4.w),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
    
            if (isExpanded) ...[
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                child: Divider(color: Colors.white.withOpacity(0.05), height: 1),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 16.h),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _buildInfoItem(
                            'Plan type',
                            planName.replaceAll('_', ' ').toUpperCase(),
                            const Color(0xFFE5E2E1),
                          ),
                        ),
                        Expanded(
                          child: _buildInfoItem(
                            'Membership Fee',
                            '₹${member.membershipFees.toStringAsFixed(0)}',
                            const Color(0xFFC3F400),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 12.h),
                    Row(
                      children: [
                        Expanded(
                          child: _buildInfoItem(
                            'Expired On',
                            _getFormattedDate(member),
                            const Color(0xFFFFA5A5),
                          ),
                        ),
                        Expanded(
                          child: _buildInfoItem(
                            'Contact Number',
                            member.contactNumber.isNotEmpty ? member.contactNumber : 'N/A',
                            const Color(0xFFE5E2E1),
                          ),
                        ),
                      ],
                    ),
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
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        title: Text(
          'INACTIVE MEMBERS',
          style: GoogleFonts.anton(letterSpacing: 1.5),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: Colors.white.withOpacity(0.05)),
        ),
      ),
      body: legacy_provider.Consumer<MemberViewModel>(
        builder: (context, viewModel, child) {
          if (viewModel.isLoading && viewModel.members.isEmpty) {
            return const Center(child: CircularProgressIndicator(color: Color(0xFFC3F400)));
          }
          if (viewModel.error != null && viewModel.members.isEmpty) {
            return Center(
              child: Padding(
                padding: EdgeInsets.all(24.w),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline, size: 64.w, color: Colors.red[400]),
                    SizedBox(height: 16.h),
                    Text(
                      'Error loading data',
                      style: GoogleFonts.anton(fontSize: 18.sp, color: Colors.white, letterSpacing: 1),
                    ),
                    SizedBox(height: 8.h),
                    Text(
                      viewModel.error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14.sp, color: const Color(0xFF8E9379)),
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
                  Icon(Icons.people_outline, size: 64.w, color: const Color(0xFF8E9379)),
                  SizedBox(height: 16.h),
                  Text(
                    'No members found',
                    style: GoogleFonts.anton(fontSize: 16.sp, color: const Color(0xFF8E9379), letterSpacing: 1),
                  ),
                ],
              ),
            );
          }

          var inactiveMembers = _getInactiveMembers(allMembers);
          inactiveMembers = _filterBySearch(inactiveMembers);

          return Column(
            children: [
              // Search Bar
              Container(
                color: const Color(0xFF0A0A0A),
                padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 8.h),
                child: SearchBar(
                  controller: _searchController,
                  hintText: 'SEARCH BY NAME OR PHONE...',
                  hintStyle: WidgetStateProperty.all(
                    GoogleFonts.jetBrainsMono(fontSize: 12.sp, color: const Color(0xFF8E9379)),
                  ),
                  textStyle: WidgetStateProperty.all(
                    GoogleFonts.jetBrainsMono(fontSize: 12.sp, color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                  leading: Icon(Icons.search, size: 20.w, color: const Color(0xFF8E9379)),
                  trailing: _searchQuery.isNotEmpty
                      ? [
                          IconButton(
                            icon: Icon(Icons.clear, size: 20.w, color: const Color(0xFF8E9379)),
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
                  backgroundColor: WidgetStateProperty.all(const Color(0xFF131313)),
                  shape: WidgetStateProperty.all(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4.w),
                      side: BorderSide(color: Colors.white.withOpacity(0.08)),
                    ),
                  ),
                  padding: WidgetStateProperty.all(
                    EdgeInsets.symmetric(horizontal: 12.w),
                  ),
                  constraints: BoxConstraints(
                    minHeight: 44.h,
                    maxHeight: 44.h,
                  ),
                  onChanged: (value) {
                    setState(() => _searchQuery = value);
                  },
                ),
              ),

              // Info Banner
              Container(
                color: const Color(0xFF0A0A0A),
                padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 16.h),
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(12.w),
                  decoration: BoxDecoration(
                    color: const Color(0xFF131313),
                    borderRadius: BorderRadius.circular(4.w),
                    border: Border.all(color: Colors.orange.withOpacity(0.2), width: 1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.block_outlined, color: const Color(0xFFFFA5A5), size: 20.w),
                          SizedBox(width: 8.w),
                          Text(
                            'INACTIVE MEMBERS: ${inactiveMembers.length}',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 13.sp,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFFFFA5A5),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        'Members whose memberships expired 90+ days ago.',
                        style: TextStyle(fontSize: 12.sp, color: const Color(0xFF8E9379)),
                      ),
                    ],
                  ),
                ),
              ),

              // List
              Expanded(
                child: ExpressiveRefreshIndicator(
                  color: const Color(0xFFC3F400),
                  backgroundColor: const Color(0xFF131313),
                  onRefresh: () async {
                    await viewModel.reloadMembers();
                  },
                  child: inactiveMembers.isEmpty
                      ? ListView(
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.5,
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      _searchQuery.isNotEmpty
                                          ? Icons.search_off
                                          : Icons.check_circle_outline,
                                      size: 56.w,
                                      color: const Color(0xFF8E9379),
                                    ),
                                    SizedBox(height: 16.h),
                                    Text(
                                      _searchQuery.isNotEmpty
                                          ? 'No matching inactive members'
                                          : 'No members inactive for 90+ days',
                                      style: TextStyle(fontSize: 14.sp, color: const Color(0xFF8E9379)),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          ],
                        )
                      : ListView.builder(
                          padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 80.h),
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
          label.toUpperCase(),
          style: GoogleFonts.jetBrainsMono(
            fontSize: 9.sp,
            color: const Color(0xFF8E9379),
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 2.h),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.sp,
            fontWeight: FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration({String? hintText, Widget? prefixIcon}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: GoogleFonts.jetBrainsMono(fontSize: 12.sp, color: const Color(0xFF8E9379)),
      prefixIcon: prefixIcon,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4.w),
        borderSide: const BorderSide(color: Colors.white10),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4.w),
        borderSide: const BorderSide(color: Colors.white10),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4.w),
        borderSide: const BorderSide(color: Color(0xFFC3F400), width: 1.5),
      ),
      filled: true,
      fillColor: const Color(0xFF131313),
      contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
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
        borderRadius: BorderRadius.circular(4.w),
        child: Container(
          padding: EdgeInsets.all(12.w),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.white10),
            borderRadius: BorderRadius.circular(4.w),
            color: const Color(0xFF131313),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18.w, color: const Color(0xFF8E9379)),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label.toUpperCase(),
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 9.sp,
                        color: const Color(0xFF8E9379),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      _dateFormatter.format(date),
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.calendar_today_outlined,
                size: 16.w,
                color: const Color(0xFF8E9379),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: GoogleFonts.jetBrainsMono(
        fontSize: 11.sp,
        fontWeight: FontWeight.bold,
        color: const Color(0xFF8E9379),
      ),
    );
  }
}