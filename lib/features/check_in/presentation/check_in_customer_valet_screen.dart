import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/time/philippine_time.dart';
import '../../../core/ui/app_text_field.dart';
import '../domain/check_in_validation.dart';
import '../state/check_in_cubit.dart';
import 'check_in_flow_exit.dart';
import 'widgets/check_in_compact_tokens.dart';
import 'widgets/check_in_footer_actions.dart';
import 'widgets/check_in_form_fields.dart';
import 'widgets/check_in_valet_type_cards.dart';

/// Step 1 — Customer and valet details
/// ([Figma](https://www.figma.com/design/70RU38Zhijrag1kwt33uMp/Valet-Parking?node-id=30-1467)).
///
/// Two-column grid (landscape):
/// | Customer information | Valet assignment |
/// | Full name            | Assigned driver  |
/// | Contact number       | Date / time      |
/// | Valet type           | Special request  |
class CheckInCustomerValetScreen extends StatefulWidget {
  const CheckInCustomerValetScreen({super.key});

  @override
  State<CheckInCustomerValetScreen> createState() =>
      _CheckInCustomerValetScreenState();
}

class _CheckInCustomerValetScreenState
    extends State<CheckInCustomerValetScreen> {
  late final TextEditingController _fullNameCtrl;
  late final TextEditingController _contactCtrl;
  late final TextEditingController _valetCtrl;
  late final TextEditingController _instructionsCtrl;

  @override
  void initState() {
    super.initState();
    final s = context.read<CheckInCubit>().state;
    _fullNameCtrl = TextEditingController(text: s.customerFullName);
    _contactCtrl = TextEditingController(text: s.contactNumber);
    _valetCtrl = TextEditingController(text: s.assignedValetDriver);
    _instructionsCtrl = TextEditingController(text: s.specialInstructions);
    if (s.dateTimeIn == null) {
      context.read<CheckInCubit>().updateCustomerStep(
        dateTimeIn: PhilippineTime.now(),
      );
    }
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _contactCtrl.dispose();
    _valetCtrl.dispose();
    _instructionsCtrl.dispose();
    super.dispose();
  }

  DateTime _selectedDateTime(DateTime? value) => value ?? PhilippineTime.now();

  String _formatDate(DateTime? d) {
    final dt = d ?? PhilippineTime.now();
    return DateFormat('MMMM d, yyyy').format(dt);
  }

  String _formatTime(DateTime? d) {
    final dt = d ?? PhilippineTime.now();
    return DateFormat('h:mm a').format(dt);
  }

  Future<void> _pickTime() async {
    final cubit = context.read<CheckInCubit>();
    final current = _selectedDateTime(cubit.state.dateTimeIn);
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return;
    final selected = PhilippineTime.replaceWallTime(
      current,
      hour: time.hour,
      minute: time.minute,
    );
    if (!_acceptDateTime(selected)) return;
    cubit.updateCustomerStep(dateTimeIn: selected);
  }

  bool _acceptDateTime(DateTime selected) {
    if (PhilippineTime.isFutureWallTime(selected)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Check-in time cannot be in the future.')),
      );
      return false;
    }
    return true;
  }

  void _onNext() {
    final fullName = _fullNameCtrl.text.trim();
    final contact = _contactCtrl.text.trim();
    final error = CheckInValidation.validateStep1(
      customerFullName: fullName,
      contactNumber: contact,
    );
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }

    context.read<CheckInCubit>().updateCustomerStep(
      customerFullName: fullName,
      contactNumber: contact,
      assignedValetDriver:
          context.read<CheckInCubit>().state.valetServiceType ==
              ValetServiceType.selfPark
          ? ''
          : _valetCtrl.text.trim(),
      specialInstructions: _instructionsCtrl.text.trim(),
    );
    context.go('/check-in/step-2');
  }

  void _onCancel() {
    exitCheckInToDashboard(context);
  }

  Widget _dateTimeFields() {
    return BlocBuilder<CheckInCubit, CheckInState>(
      buildWhen: (a, b) => a.dateTimeIn != b.dateTimeIn,
      builder: (context, state) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: CheckInFormField(
              label: 'DATE IN',
              child: _DateTimeDisplay(
                text: _formatDate(state.dateTimeIn),
                icon: Icons.calendar_today_outlined,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: CheckInFormField(
              label: 'TIME IN',
              child: _DateTimeInput(
                semanticsLabel: 'Select check-in time',
                text: _formatTime(state.dateTimeIn),
                icon: Icons.access_time_outlined,
                onTap: _pickTime,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _specialRequestField() {
    return CheckInFormField(
      label: 'SPECIAL REQUEST (OPTIONAL)',
      child: CheckInTextField(
        controller: _instructionsCtrl,
        maxLines: 3,
        minHeight: 64,
        hint: 'e.g fragile items inside, handle with care...',
      ),
    );
  }

  /// Left column: customer block + valet type cards.
  Widget _columnCustomerAndValetType() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CheckInSectionTitle(text: 'CUSTOMER INFORMATION'),
        const SizedBox(height: CheckInCompactTokens.sectionGap),
        CheckInFormField(
          label: 'FULL NAME (OPTIONAL)',
          child: CheckInTextField(
            controller: _fullNameCtrl,
            hint: 'Enter customer name',
          ),
        ),
        const SizedBox(height: CheckInCompactTokens.fieldGap),
        CheckInFormField(
          label: 'CONTACT NUMBER (OPTIONAL)',
          child: CheckInTextField(
            controller: _contactCtrl,
            keyboardType: TextInputType.phone,
            hint: '09XX XXX XXXX',
          ),
        ),
        const SizedBox(height: CheckInCompactTokens.blockGap),
        Text('VALET TYPE', style: CheckInCompactTokens.inlineLabel()),
        const SizedBox(height: 6),
        const CheckInValetTypeCards(),
      ],
    );
  }

  Widget _assignedValetDriverField() {
    return BlocBuilder<CheckInCubit, CheckInState>(
      buildWhen: (a, b) => a.valetServiceType != b.valetServiceType,
      builder: (context, state) {
        final selfPark = state.valetServiceType == ValetServiceType.selfPark;
        if (selfPark && _valetCtrl.text.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _valetCtrl.clear();
          });
        }
        return CheckInFormField(
          label: 'DRIVER IN (OPTIONAL)',
          child: CheckInTextField(
            controller: _valetCtrl,
            hint: selfPark
                ? 'Not applicable for self-park'
                : 'Enter driver name',
            enabled: !selfPark,
          ),
        );
      },
    );
  }

  /// Right column: valet assignment + special request.
  Widget _columnValetAssignmentAndSpecial() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CheckInSectionTitle(text: 'VALET ASSIGNMENT'),
        const SizedBox(height: CheckInCompactTokens.sectionGap),
        _assignedValetDriverField(),
        const SizedBox(height: CheckInCompactTokens.fieldGap),
        _dateTimeFields(),
        const SizedBox(height: 20),
        _specialRequestField(),
      ],
    );
  }

  /// Stacked layout for narrow / portrait.
  Widget _narrowBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CheckInSectionTitle(text: 'CUSTOMER INFORMATION'),
        const SizedBox(height: CheckInCompactTokens.sectionGap),
        CheckInFormField(
          label: 'FULL NAME (OPTIONAL)',
          child: CheckInTextField(
            controller: _fullNameCtrl,
            hint: 'Enter customer name',
          ),
        ),
        const SizedBox(height: CheckInCompactTokens.fieldGap),
        CheckInFormField(
          label: 'CONTACT NUMBER (OPTIONAL)',
          child: CheckInTextField(
            controller: _contactCtrl,
            keyboardType: TextInputType.phone,
            hint: '09XX XXX XXXX',
          ),
        ),
        const SizedBox(height: CheckInCompactTokens.blockGap),
        const CheckInSectionTitle(text: 'VALET ASSIGNMENT'),
        const SizedBox(height: CheckInCompactTokens.sectionGap),
        _assignedValetDriverField(),
        const SizedBox(height: CheckInCompactTokens.fieldGap),
        _dateTimeFields(),
        const SizedBox(height: CheckInCompactTokens.blockGap),
        Text('VALET TYPE', style: CheckInCompactTokens.inlineLabel()),
        const SizedBox(height: 6),
        const CheckInValetTypeCards(),
        const SizedBox(height: CheckInCompactTokens.fieldGap),
        _specialRequestField(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        CheckInCompactTokens.screenPaddingH,
        CheckInCompactTokens.screenPaddingTop,
        CheckInCompactTokens.screenPaddingH,
        CheckInCompactTokens.screenPaddingBottom,
      ),
      child: TextFieldTapRegion(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isLandscape =
                        MediaQuery.orientationOf(context) ==
                        Orientation.landscape;
                    final useTwoColumns =
                        isLandscape && constraints.maxWidth >= 400;

                    if (!useTwoColumns) {
                      return _narrowBody();
                    }

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _columnCustomerAndValetType()),
                        VerticalDivider(
                          width: CheckInCompactTokens.columnDividerWidth,
                          thickness: 1,
                          color: AppThemeColors.of(context).cardBorder,
                        ),
                        Expanded(child: _columnValetAssignmentAndSpecial()),
                      ],
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: CheckInCompactTokens.footerGap),
            CheckInFooterActions(
              onCancel: _onCancel,
              primaryLabel: 'Next: Vehicle Details',
              onPrimary: _onNext,
            ),
          ],
        ),
      ),
    );
  }
}

class _DateTimeDisplay extends StatelessWidget {
  const _DateTimeDisplay({required this.text, required this.icon});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Check-in date',
      readOnly: true,
      child: AppReadOnlyField(
        minHeight: CheckInCompactTokens.inputMinHeight,
        padding: CheckInCompactTokens.inputPadding,
        child: Row(
          children: [
            Expanded(
              child: Text(text, style: CheckInCompactTokens.dateTimeAccent()),
            ),
            Icon(icon, size: 20),
          ],
        ),
      ),
    );
  }
}

class _DateTimeInput extends StatelessWidget {
  const _DateTimeInput({
    required this.semanticsLabel,
    required this.text,
    required this.icon,
    required this.onTap,
  });

  final String semanticsLabel;
  final String text;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticsLabel,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: AppReadOnlyField(
          minHeight: CheckInCompactTokens.inputMinHeight,
          padding: CheckInCompactTokens.inputPadding,
          child: Row(
            children: [
              Expanded(
                child: Text(text, style: CheckInCompactTokens.dateTimeAccent()),
              ),
              Icon(icon, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
