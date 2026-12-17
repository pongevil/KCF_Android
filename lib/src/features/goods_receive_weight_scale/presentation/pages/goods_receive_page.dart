import 'dart:async';

import 'package:bs_mobile/index.dart';
import 'package:bs_mobile/src/core/helpers/quantity_formatter.dart';
import 'package:bs_mobile/src/core/theme/theme_extensions.dart';
import 'package:bs_mobile/src/app/di/injection.dart';
import 'package:bs_mobile/src/features/device_settings/repository/device_settings_repository.dart';
import 'package:bs_mobile/src/features/goods_receive_weight_scale/models/goods_receive_models.dart';
import 'package:bs_mobile/src/features/goods_receive_weight_scale/presentation/bloc/goods_receive_bloc.dart';
import 'package:bs_mobile/src/features/goods_receive_weight_scale/repository/goods_receive_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class GoodsReceivePage extends StatefulWidget {
  const GoodsReceivePage({super.key});

  @override
  State<GoodsReceivePage> createState() => _GoodsReceivePageState();
}

class _GoodsReceivePageState extends State<GoodsReceivePage> {
  static const double _actionButtonHeight = 76;
  static const int _defaultScalePort = 4660;

  final _cartController = TextEditingController();
  final _cartFocus = FocusNode();
  ReceiveSku? _sku;
  PackagingOption? _packaging;
  String? _itemType;
  String? _itemGroup;
  String? _productId;
  String? _itemGrade;
  bool _gradeMismatch = false;
  WeightScaleMapping? _selectedMapping;
  WeightReading? _latestReading;
  bool _orderHasPrinted = false;
  Timer? _weightPollingTimer;

  bool get _orderInputsLocked {
    final state = context.read<GoodsReceiveBloc>().state;
    return _orderHasPrinted ||
        state is GoodsReceiveSubmitting ||
        state is GoodsReceiveClosing;
  }

  @override
  void initState() {
    super.initState();
    _loadDeviceSettings();
  }

  Future<void> _loadDeviceSettings() async {
    final deviceRepo = getIt<DeviceSettingsRepository>();
    final goodsRepo = getIt<GoodsReceiveRepository>();
    try {
      final settings = await deviceRepo.load();
      if (!mounted) return;

      if (settings.packingLine.isNotEmpty) {
        try {
          final mappings = await goodsRepo.fetchScaleMappings();
          WeightScaleMapping? mapping;
          for (final candidate in mappings) {
            if (candidate.packingLine == settings.packingLine) {
              mapping = candidate;
              break;
            }
          }
          if (mounted && mapping != null) {
            setState(() {
              _selectedMapping = mapping;
            });
          }
        } catch (e) {
          // Continue without mapping
        }
      }

      if (mounted) {
        context.read<GoodsReceiveBloc>().add(
          GoodsReceiveLoadRequested(settings.packingLine),
        );
      }
    } catch (e) {
      if (mounted) {
        CustomShowAlert.showWarning('Failed to load device settings');
        context.read<GoodsReceiveBloc>().add(
          const GoodsReceiveLoadRequested(''),
        );
      }
    }
  }

  @override
  void dispose() {
    _weightPollingTimer?.cancel();
    _cartController.dispose();
    _cartFocus.dispose();
    super.dispose();
  }

  void _requestWeight(GoodsReceiveSetup setup, {bool silent = false}) {
    _weightPollingTimer?.cancel();
    if (!mounted) return;
    final bloc = context.read<GoodsReceiveBloc>();
    if (bloc.state is GoodsReceiveSubmitting ||
        bloc.state is GoodsReceiveClosing) {
      return;
    }
    bloc.add(
      GoodsReceiveWeightRequested(
        setup,
        scaleIp: _selectedMapping?.scaleIp ?? setup.station.scaleIp ?? '',
        scalePort: _selectedMapping?.scalePort ?? _defaultScalePort,
        silent: silent,
      ),
    );
  }

  void _scheduleWeightRead(
    GoodsReceiveSetup setup, {
    Duration delay = const Duration(seconds: 1),
  }) {
    _weightPollingTimer?.cancel();
    _weightPollingTimer = Timer(delay, () {
      if (mounted) _requestWeight(setup, silent: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<GoodsReceiveBloc, GoodsReceiveState>(
      listener: (context, state) {
        if (state is GoodsReceiveReady) {
          _cartFocus.requestFocus();
          _requestWeight(state.setup, silent: _latestReading != null);
        } else if (state is GoodsReceiveWeightReady) {
          _latestReading = state.reading;
          _scheduleWeightRead(state.setup);
        } else if (state is GoodsReceiveWaitingForUnload) {
          _latestReading = state.reading;
          _scheduleWeightRead(state.setup);
        } else if (state is GoodsReceiveWeightFailure) {
          _scheduleWeightRead(state.setup, delay: const Duration(seconds: 2));
        } else if (state is GoodsReceiveSubmitting ||
            state is GoodsReceiveClosing) {
          _weightPollingTimer?.cancel();
        } else if (state is GoodsReceiveFailure) {
          CustomShowAlert.showWarning(state.message);
          if (state.setup != null) _scheduleWeightRead(state.setup!);
        } else if (state is GoodsReceiveSuccess) {
          CustomShowAlert.showSuccess(
            context.tr(
              'goods_receive.print_success',
              fallback: 'บันทึกและพิมพ์ Label สำเร็จ',
            ),
          );
          _orderHasPrinted = true;
          _cartFocus.unfocus();
          _requestWeight(state.setup, silent: true);
        } else if (state is GoodsReceiveCloseSuccess) {
          CustomShowAlert.showSuccess(state.message);
          _cartController.clear();
          _itemType = null;
          _itemGroup = null;
          _productId = null;
          _sku = null;
          _itemGrade = null;
          _packaging = null;
          _gradeMismatch = false;
          _latestReading = null;
          _orderHasPrinted = false;
          _cartFocus.requestFocus();
          _requestWeight(state.setup);
        }
      },
      builder: (context, state) {
        final setup = switch (state) {
          GoodsReceiveReady s => s.setup,
          GoodsReceiveWeightLoading s => s.setup,
          GoodsReceiveWeightReady s => s.setup,
          GoodsReceiveWaitingForUnload s => s.setup,
          GoodsReceiveWeightFailure s => s.setup,
          GoodsReceiveSubmitting s => s.setup,
          GoodsReceiveSuccess s => s.setup,
          GoodsReceiveClosing s => s.setup,
          GoodsReceiveCloseSuccess s => s.setup,
          GoodsReceiveFailure s => s.setup,
          _ => null,
        };
        final reading =
            switch (state) {
              GoodsReceiveWeightReady s => s.reading,
              GoodsReceiveWaitingForUnload s => s.reading,
              GoodsReceiveSubmitting s => s.reading,
              GoodsReceiveFailure s => s.reading,
              _ => null,
            } ??
            _latestReading;
        return Scaffold(
          appBar: CustomGradientAppBar(
            title: context.tr(
              'goods_receive.title',
              fallback: 'รับสินค้าจากเครื่องชั่ง',
            ),
            subtitle: context.tr(
              'goods_receive.code',
              fallback: 'D0004 Goods Receive Weight Scale',
            ),
            variant: CustomGradientAppBarVariant.green,
            actionIcon: Icons.description_outlined,
            actionTooltip: context.tr(
              'goods_receive.station',
              fallback: 'ข้อมูลจุดชั่ง',
            ),
            largeActionButton: true,
            onActionPressed: setup == null
                ? null
                : () => _showStationDetails(context, setup),
          ),
          body: setup == null
              ? Center(
                  child: state is GoodsReceiveFailure
                      ? CustomButton(
                          text: context.tr('common.retry', fallback: 'ลองใหม่'),
                          onPressed: () => context.read<GoodsReceiveBloc>().add(
                            const GoodsReceiveLoadRequested(''),
                          ),
                        )
                      : const CircularProgressIndicator(),
                )
              : _responsiveContent(context, setup, reading, state),
        );
      },
    );
  }

  Widget _responsiveContent(
    BuildContext context,
    GoodsReceiveSetup setup,
    WeightReading? reading,
    GoodsReceiveState state,
  ) {
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final landscape = constraints.maxWidth >= constraints.maxHeight;
          final designSize = landscape
              ? const Size(1180, 620)
              : const Size(720, 980);
          return SizedBox.expand(
            child: FittedBox(
              fit: BoxFit.contain,
              alignment: Alignment.topCenter,
              child: SizedBox.fromSize(
                size: designSize,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: landscape
                      ? _landscapeLayout(context, setup, reading, state)
                      : _portraitLayout(context, setup, reading, state),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _landscapeLayout(
    BuildContext context,
    GoodsReceiveSetup setup,
    WeightReading? reading,
    GoodsReceiveState state,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 3,
          child: Column(
            children: [
              _itemFilterRow(context, setup),
              const SizedBox(height: 10),
              Expanded(child: _skuSelection(context, setup)),
            ],
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _packagingSelector(context, setup),
              const SizedBox(height: 10),
              Expanded(child: _weightPanel(context, setup, reading, state)),
              const SizedBox(height: 14),
              _actionButtons(context, setup, reading, state),
            ],
          ),
        ),
      ],
    );
  }

  Widget _portraitLayout(
    BuildContext context,
    GoodsReceiveSetup setup,
    WeightReading? reading,
    GoodsReceiveState state,
  ) {
    return Column(
      children: [
        _itemFilterRow(context, setup),
        const SizedBox(height: 12),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 3, child: _skuSelection(context, setup)),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _packagingSelector(context, setup),
                    const SizedBox(height: 10),
                    Expanded(
                      child: _weightPanel(context, setup, reading, state),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _actionButtons(context, setup, reading, state),
      ],
    );
  }

  Future<void> _showStationDetails(
    BuildContext context,
    GoodsReceiveSetup setup,
  ) {
    final mapping = _selectedMapping;
    final scaleIp = ToDisplayShow.trimOrNull(
      mapping?.scaleIp ?? setup.station.scaleIp,
    );
    final scalePort = mapping?.scalePort ?? _defaultScalePort;
    final printerIp = ToDisplayShow.trimOrNull(
      mapping?.printerIp ?? setup.station.printerIp,
    );
    final unavailable = context.tr('common.not_available', fallback: 'N/A');
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: AppText(
          context.tr('goods_receive.station', fallback: 'ข้อมูลจุดชั่ง'),
          fontWeight: FontWeight.w700,
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              _info(
                context.tr('goods_receive.line', fallback: 'Line'),
                setup.station.lineName,
              ),
              _info(
                context.tr('goods_receive.scale', fallback: 'เครื่องชั่ง'),
                setup.station.scaleName,
              ),
              _info(
                context.tr('goods_receive.printer', fallback: 'Printer'),
                setup.station.printerName,
              ),
              const Divider(),
              _info(
                context.tr(
                  'goods_receive.scale_address',
                  fallback: 'IP:Port เครื่องชั่ง',
                ),
                scaleIp == null ? unavailable : '$scaleIp:$scalePort',
              ),
              _info(
                context.tr(
                  'goods_receive.printer_address',
                  fallback: 'IP เครื่องพิมพ์',
                ),
                printerIp ?? unavailable,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: AppText(context.tr('common.close', fallback: 'ปิด')),
          ),
        ],
      ),
    );
  }

  Widget _cartField(BuildContext context) {
    return CustomTextField(
      controller: _cartController,
      focusNode: _cartFocus,
      labelText: context.tr(
        'goods_receive.step_scan_cart',
        fallback: '1. Scan Cart ID',
      ),
      hintText: context.tr(
        'goods_receive.cart_hint',
        fallback: 'สแกนหมายเลขรถเข็น',
      ),
      prefixIcon: const Icon(Icons.qr_code_scanner_rounded),
      keyboardType: TextInputType.none,
      readOnly: _orderInputsLocked,
      onChanged: (_) => _setSkuFilters(),
      textInputAction: TextInputAction.done,
      onFieldSubmitted: (_) => FocusScope.of(context).unfocus(),
    );
  }

  List<String> _filterOptions(Iterable<String?> values) =>
      values.nonNulls.where((value) => value.isNotEmpty).toSet().toList()
        ..sort();

  void _setSkuFilters({String? type, String? group, String? productId}) {
    setState(() {
      _itemType = type;
      _itemGroup = group;
      _productId = productId;
      _itemGrade = null;
      _gradeMismatch = false;
      _sku = null;
      _packaging = null;
    });
  }

  void _selectItemGrade(BuildContext context, String grade) {
    final sku = _sku;
    if (sku == null) return;
    if (sku.grade?.toUpperCase() != grade) {
      setState(() {
        _itemGrade = null;
        _packaging = null;
        _gradeMismatch = true;
      });
      CustomShowAlert.showWarning(
        context.tr(
          'goods_receive.grade_mismatch',
          fallback:
              'Grade {grade} ไม่ตรงกับ SKU {sku} กรุณาเลือก Grade ให้ตรงกับสินค้า',
          params: {'grade': grade, 'sku': sku.code},
        ),
      );
      return;
    }

    if (_itemGrade == grade) return;
    setState(() {
      _itemGrade = grade;
      _packaging = null;
      _gradeMismatch = false;
    });
  }

  String? _selectedCategoryId(GoodsReceiveSetup setup) => setup.itemTypes
      ?.where((option) => option.id == _itemType)
      .firstOrNull
      ?.parentId;

  Widget _itemDropdown({
    required String label,
    required String? value,
    required Map<String, String> options,
    required bool canSelect,
    required ValueChanged<String> onChanged,
  }) {
    return Customdropdown<String>(
      key: ValueKey((label, value)),
      label: label,
      compact: true,
      enabled: canSelect && !_orderInputsLocked && options.isNotEmpty,
      value: value,
      items: options.keys.toList(),
      itemToString: (id) => options[id]!,
      onChanged: (selected) {
        if (selected != null && selected != value) onChanged(selected);
      },
    );
  }

  Widget _itemFilterRow(BuildContext context, GoodsReceiveSetup setup) {
    final categoryId = _selectedCategoryId(setup);
    final types = setup.itemTypes;
    final groups = setup.itemGroups;
    final products = setup.products.where(
      (product) => _itemGroup != null && product.parentId == _itemGroup,
    );
    return Row(
      spacing: 8,
      children: [
        Expanded(flex: 5, child: _cartField(context)),
        Expanded(
          flex: 4,
          child: _itemDropdown(
            label: context.tr(
              'goods_receive.step_item_type',
              fallback: '2. เลือกชนิด Item',
            ),
            value: _itemType,
            canSelect: _cartController.text.trim().isNotEmpty,
            options: types == null
                ? {
                    for (final value in _filterOptions(
                      setup.skus.map((sku) => sku.itemType),
                    ))
                      value: value,
                  }
                : {for (final type in types) type.id: type.name},
            onChanged: (value) => _setSkuFilters(type: value),
          ),
        ),
        Expanded(
          flex: 4,
          child: _itemDropdown(
            label: context.tr(
              'goods_receive.step_item_group',
              fallback: '3. เลือกกลุ่ม Item',
            ),
            value: _itemGroup,
            canSelect: _itemType != null,
            options: groups == null
                ? {
                    for (final value in _filterOptions(
                      setup.skus
                          .where((sku) => sku.itemType == _itemType)
                          .map((sku) => sku.itemGroup),
                    ))
                      value: value,
                  }
                : {
                    for (final group in groups)
                      if (categoryId != null && group.parentId == categoryId)
                        group.id: group.name,
                  },
            onChanged: (value) => _setSkuFilters(type: _itemType, group: value),
          ),
        ),
        Expanded(
          flex: 4,
          child: _itemDropdown(
            label: context.tr(
              'goods_receive.step_product',
              fallback: '4. เลือกสินค้า',
            ),
            value: _productId,
            canSelect: _itemGroup != null,
            options: {for (final product in products) product.id: product.name},
            onChanged: (value) => _setSkuFilters(
              type: _itemType,
              group: _itemGroup,
              productId: value,
            ),
          ),
        ),
      ],
    );
  }

  Widget _skuSelection(BuildContext context, GoodsReceiveSetup setup) {
    final categoryId = _selectedCategoryId(setup);
    final visibleSkus = _productId == null
        ? const <ReceiveSku>[]
        : setup.skus
              .where((sku) {
                final matchesType = setup.itemTypes == null
                    ? sku.itemType == _itemType
                    : sku.categoryId == categoryId;
                final matchesGroup = setup.itemGroups == null
                    ? sku.itemGroup == _itemGroup
                    : sku.subCategoryId == _itemGroup;
                return matchesType &&
                    matchesGroup &&
                    sku.productId == _productId;
              })
              .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _skuSelector(context, visibleSkus)),
        const SizedBox(height: 10),
        AppText(
          context.tr(
            'goods_receive.step_item_grade',
            fallback: '6. เลือก Grade Item',
          ),
          fontWeight: FontWeight.w700,
        ),
        const SizedBox(height: 4),
        if (setup.grades.isEmpty)
          AppText(
            context.tr(
              'goods_receive.no_grade_options',
              fallback: 'ไม่พบ Grade Item ที่เปิดใช้งาน',
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 8,
              children: [
                for (final grade in setup.grades)
                  ChoiceChip(
                    label: AppText(grade.name),
                    selected: grade.id == _itemGrade,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onSelected: _orderInputsLocked || _sku == null
                        ? null
                        : (_) => _selectItemGrade(context, grade.id),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _skuSelector(BuildContext context, List<ReceiveSku> skus) {
    final cs = context.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppText(
          context.tr(
            'goods_receive.step_select_sku',
            fallback: '5. เลือก SKU สินค้า',
          ),
          fontWeight: FontWeight.w700,
        ),
        const SizedBox(height: 6),
        Expanded(
          child: skus.isEmpty
              ? Center(
                  child: AppText(
                    _productId == null
                        ? context.tr(
                            'goods_receive.product_required',
                            fallback: 'กรุณาเลือกสินค้า',
                          )
                        : context.tr(
                            'goods_receive.no_matching_skus',
                            fallback: 'ไม่พบ SKU ที่ตรงกับรายการที่เลือก',
                          ),
                  ),
                )
              : Scrollbar(
                  child: GridView.builder(
                    key: const Key('goods-receive-sku-grid'),
                    primary: false,
                    physics: const ClampingScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      childAspectRatio: 1.55,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                    ),
                    itemCount: skus.length,
                    itemBuilder: (_, index) {
                      final sku = skus[index];
                      final selected = sku == _sku;
                      return InkWell(
                        onTap: _orderInputsLocked
                            ? null
                            : () {
                                if (_sku?.id == sku.id) return;
                                setState(() {
                                  _sku = sku;
                                  _itemGrade = null;
                                  _packaging = null;
                                  _gradeMismatch = false;
                                });
                              },
                        borderRadius: BorderRadius.circular(12),
                        child: Card(
                          margin: EdgeInsets.zero,
                          clipBehavior: Clip.antiAlias,
                          color: selected ? cs.primaryContainer : cs.surface,
                          shape: RoundedRectangleBorder(
                            side: BorderSide(
                              color: selected ? cs.primary : cs.outlineVariant,
                              width: selected ? 2 : 1,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: _SkuImage(sku: sku)),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                child: Column(
                                  children: [
                                    AppText(
                                      sku.name,
                                      fontWeight: FontWeight.w600,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    AppText(
                                      sku.code,
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _packagingSelector(BuildContext context, GoodsReceiveSetup setup) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppText(
          context.tr(
            'goods_receive.step_packaging',
            fallback: '7. เลือก Packaging',
          ),
          fontWeight: FontWeight.w700,
        ),
        const SizedBox(height: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 144),
          child: SingleChildScrollView(
            primary: false,
            child: Wrap(
              spacing: 10,
              runSpacing: 6,
              children: [
                for (final packaging in setup.packagings)
                  ChoiceChip(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                    visualDensity: VisualDensity.standard,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    label: AppText(
                      '${packaging.name} '
                      '(${packaging.capacityKg.toStringAsFixed(0)} kg)',
                      fontSize: 16,
                    ),
                    selected: packaging == _packaging,
                    onSelected: _orderInputsLocked || _itemGrade == null
                        ? null
                        : (_) => setState(() => _packaging = packaging),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _weightPanel(
    BuildContext context,
    GoodsReceiveSetup setup,
    WeightReading? reading,
    GoodsReceiveState state,
  ) {
    final cs = context.colorScheme;
    final displayWeightKg = reading == null
        ? null
        : QuantityFormatter.roundHalfUp(reading.weightKg, decimalPlaces: 2);
    final loading = state is GoodsReceiveWeightLoading;
    final weightFailure = state is GoodsReceiveWeightFailure;
    final waitingForUnload =
        state is GoodsReceiveSuccess || state is GoodsReceiveWaitingForUnload;
    final hasPrintableWeight =
        reading?.isStable == true && (reading?.weightKg ?? 0) > 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: cs.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.scale_rounded, size: 64, color: cs.primary),
          const SizedBox(height: 16),
          AppText(
            context.tr('goods_receive.step_weigh', fallback: '8. ชั่งน้ำหนัก'),
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          const SizedBox(height: 12),
          AppText(
            '${displayWeightKg?.toStringAsFixed(2) ?? '--'} kg',
            fontSize: 52,
            fontWeight: FontWeight.w800,
            color: cs.primary,
          ),
          const SizedBox(height: 8),
          AppText(
            waitingForUnload
                ? context.tr(
                    'goods_receive.waiting_for_unload',
                    fallback:
                        'ยกสินค้าออกให้เครื่องชั่งกลับเป็น 0 ก่อนชั่งรอบถัดไป',
                  )
                : loading
                ? context.tr(
                    'goods_receive.waiting_stable',
                    fallback: 'กำลังรอค่าน้ำหนักนิ่งจากเครื่องชั่ง...',
                  )
                : hasPrintableWeight
                ? context.tr(
                    'goods_receive.stable',
                    fallback: 'น้ำหนักนิ่ง พร้อมยืนยัน',
                  )
                : weightFailure
                ? context.tr(
                    'goods_receive.reconnecting_scale',
                    fallback: 'ไม่สามารถอ่านน้ำหนัก กำลังเชื่อมต่อใหม่...',
                  )
                : context.tr(
                    'goods_receive.waiting_weight',
                    fallback: 'กำลังเชื่อมต่อเครื่องชั่ง...',
                  ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  String? _missingSelectionWarning(BuildContext context) {
    final message = switch ((
      _cartController.text.trim(),
      _itemType,
      _itemGroup,
      _productId,
      _sku,
      _itemGrade,
      _packaging,
    )) {
      ('', _, _, _, _, _, _) => (
        'goods_receive.cart_required',
        'กรุณาสแกน Cart ID',
      ),
      (_, null, _, _, _, _, _) => (
        'goods_receive.item_type_required',
        'กรุณาเลือกชนิด Item',
      ),
      (_, _, null, _, _, _, _) => (
        'goods_receive.item_group_required',
        'กรุณาเลือกกลุ่ม Item',
      ),
      (_, _, _, null, _, _, _) => (
        'goods_receive.product_required',
        'กรุณาเลือกสินค้า',
      ),
      (_, _, _, _, null, _, _) => (
        'goods_receive.sku_required',
        'กรุณาเลือก SKU สินค้า',
      ),
      (_, _, _, _, _, null, _) => (
        'goods_receive.grade_required',
        'กรุณาเลือก Grade Item',
      ),
      (_, _, _, _, _, _, null) => (
        'goods_receive.packaging_required',
        'กรุณาเลือก Packaging',
      ),
      _ => null,
    };
    return message == null
        ? null
        : context.tr(message.$1, fallback: message.$2);
  }

  Widget _confirmButton(
    BuildContext context,
    GoodsReceiveSetup setup,
    WeightReading? reading,
    GoodsReceiveState state,
  ) {
    final hasWeight =
        state is GoodsReceiveWeightReady &&
        reading != null &&
        reading.isStable &&
        reading.weightKg > 0;
    final missingSelection = _missingSelectionWarning(context);
    final isEnabled =
        !_gradeMismatch &&
        state is! GoodsReceiveSubmitting &&
        state is! GoodsReceiveClosing &&
        state is! GoodsReceiveSuccess &&
        state is! GoodsReceiveWaitingForUnload &&
        (missingSelection != null || hasWeight);

    return CustomButton(
      text: context.tr(
        'goods_receive.step_confirm_print',
        fallback: '9. ยืนยันการ Print',
      ),
      icon: Icons.print_rounded,
      variant: CustomButtonVariant.success,
      height: _actionButtonHeight,
      maxTextLines: 2,
      width: double.infinity,
      onPressed: !isEnabled
          ? null
          : () {
              if (missingSelection != null) {
                CustomShowAlert.showWarning(missingSelection);
                return;
              }

              final sku = _sku;
              final packaging = _packaging;
              final cartId = _cartController.text.trim();
              if (!hasWeight || sku == null || packaging == null) return;

              final roundedWeightKg = QuantityFormatter.roundHalfUp(
                reading.weightKg,
                decimalPlaces: 2,
              );
              context.read<GoodsReceiveBloc>().add(
                GoodsReceiveSubmitRequested(
                  setup: setup,
                  reading: reading,
                  request: GoodsReceiveRequest(
                    cartId: cartId,
                    skuId: sku.id,
                    packagingId: packaging.id,
                    weightKg: roundedWeightKg,
                    lineId: setup.station.lineId,
                    scaleId: setup.station.scaleId,
                    printerId: setup.station.printerId,
                    batchNo: setup.latestBatch?.batchNo ?? '',
                    printerIp:
                        _selectedMapping?.printerIp ??
                        setup.station.printerIp ??
                        '',
                    printerToken: _selectedMapping?.printerToken ?? '',
                    traceId:
                        'GR-${DateTime.now().toUtc().microsecondsSinceEpoch}',
                  ),
                ),
              );
            },
    );
  }

  Widget _actionButtons(
    BuildContext context,
    GoodsReceiveSetup setup,
    WeightReading? reading,
    GoodsReceiveState state,
  ) {
    final busy =
        state is GoodsReceiveSubmitting || state is GoodsReceiveClosing;
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: _confirmButton(context, setup, reading, state),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: CustomButton(
            text: context.tr(
              'goods_receive.step_close_order',
              fallback: '10. Close Order',
            ),
            icon: Icons.inventory_2_outlined,
            variant: busy
                ? CustomButtonVariant.disabled
                : CustomButtonVariant.danger,
            height: _actionButtonHeight,
            maxTextLines: 2,
            width: double.infinity,
            onPressed: busy ? null : () => _confirmCloseOrder(context, setup),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmCloseOrder(
    BuildContext context,
    GoodsReceiveSetup setup,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: AppText(
          context.tr(
            'goods_receive.close_order_title',
            fallback: 'ยืนยันปิด Order',
          ),
          fontWeight: FontWeight.w700,
        ),
        content: AppText(
          context.tr(
            'goods_receive.close_order_message',
            fallback:
                'ปิด Order ล่าสุดของ Line ${setup.station.lineName} หรือไม่?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: AppText(context.tr('common.cancel', fallback: 'ยกเลิก')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: AppText(context.tr('common.confirm', fallback: 'ยืนยัน')),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) return;
    context.read<GoodsReceiveBloc>().add(GoodsReceiveCloseRequested(setup));
  }

  Widget _info(String label, String value) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AppText('$label: ', fontWeight: FontWeight.w600),
      Expanded(child: AppText(value)),
    ],
  );
}

class _SkuImage extends StatelessWidget {
  const _SkuImage({required this.sku});

  final ReceiveSku sku;

  @override
  Widget build(BuildContext context) {
    final emptyImage = SizedBox(
      key: Key('goods-receive-sku-image-empty-${sku.id}'),
    );
    final imageUrl = sku.imageUrl;
    if (imageUrl == null || imageUrl.trim().isEmpty) return emptyImage;

    return Image.network(
      imageUrl.trim(),
      key: Key('goods-receive-sku-image-${sku.id}'),
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => emptyImage,
    );
  }
}
