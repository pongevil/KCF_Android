import 'package:bs_mobile/src/app/di/injection.dart';
import 'package:bs_mobile/src/core/localization/locale_service.dart';
import 'package:bs_mobile/src/features/device_settings/models/device_connection_settings.dart';
import 'package:bs_mobile/src/features/device_settings/repository/device_settings_repository.dart';
import 'package:bs_mobile/src/features/goods_receive_weight_scale/models/goods_receive_models.dart';
import 'package:bs_mobile/src/features/goods_receive_weight_scale/presentation/bloc/goods_receive_bloc.dart';
import 'package:bs_mobile/src/features/goods_receive_weight_scale/presentation/pages/goods_receive_page.dart';
import 'package:bs_mobile/src/features/goods_receive_weight_scale/repository/goods_receive_repository.dart';
import 'package:bs_mobile/src/shared/ui/widgets/custom_button.dart';
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockDeviceSettingsRepository extends Mock
    implements DeviceSettingsRepository {}

class MockGoodsReceiveRepository extends Mock
    implements GoodsReceiveRepository {}

class FakeGoodsReceiveRequest extends Fake implements GoodsReceiveRequest {}

void main() {
  late MockDeviceSettingsRepository deviceRepository;
  late MockGoodsReceiveRepository goodsRepository;
  final dropdowns = find.byType(DropdownButtonFormField<String>);

  Future<void> scanCart(WidgetTester tester) async {
    await tester.enterText(find.byType(EditableText), 'CART-001');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  Future<void> selectDropdown(
    WidgetTester tester,
    int index,
    String label,
  ) async {
    await tester.tap(dropdowns.at(index));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  Future<void> selectProduct(WidgetTester tester) async {
    await scanCart(tester);
    await selectDropdown(tester, 0, 'Poultry');
    await selectDropdown(tester, 1, 'Breast');
    await selectDropdown(tester, 2, 'Whole chicken');
  }

  const mapping = WeightScaleMapping(
    id: 'S01',
    packingLine: 'Line 1',
    scaleName: 'Scale 1',
    scaleIp: '10.60.61.62',
    scalePort: 4660,
    printerName: 'Printer 1',
    printerIp: '10.60.10.135',
    printerToken: 'mapping-token',
    isActive: true,
  );
  const setup = GoodsReceiveSetup(
    station: WeightScaleStation(
      lineId: 'L01',
      lineName: 'Line 1',
      scaleId: 'S01',
      scaleName: 'Scale 1',
      printerId: 'P01',
      printerName: 'Printer 1',
      scaleIp: '10.60.61.62',
      printerIp: '10.60.10.135',
    ),
    itemTypes: [
      ReceiveCatalogOption(id: 'type', name: 'Poultry', parentId: 'category'),
    ],
    itemGroups: [
      ReceiveCatalogOption(id: 'group', name: 'Breast', parentId: 'category'),
    ],
    products: [
      ReceiveCatalogOption(
        id: 'product',
        name: 'Whole chicken',
        parentId: 'group',
      ),
    ],
    grades: [ReceiveCatalogOption(id: 'A', name: 'A')],
    skus: [
      ReceiveSku(
        id: '1',
        code: 'FG001',
        name: 'Chicken',
        categoryId: 'category',
        subCategoryId: 'group',
        productId: 'product',
        grade: 'A',
      ),
    ],
    packagings: [PackagingOption(id: 'PK5', name: '5 kg', capacityKg: 5)],
  );

  setUpAll(() => registerFallbackValue(FakeGoodsReceiveRequest()));

  setUp(() async {
    await getIt.reset();
    deviceRepository = MockDeviceSettingsRepository();
    goodsRepository = MockGoodsReceiveRepository();
    getIt.registerSingleton<DeviceSettingsRepository>(deviceRepository);
    getIt.registerSingleton<GoodsReceiveRepository>(goodsRepository);

    when(
      () => deviceRepository.load(),
    ).thenAnswer((_) async => const DeviceConnectionSettings());
    when(
      () => goodsRepository.fetchSetup(deviceId: ''),
    ).thenAnswer((_) async => setup);
    when(
      () => goodsRepository.readWeight(
        scaleId: 'S01',
        scaleIp: mapping.scaleIp,
        scalePort: mapping.scalePort,
      ),
    ).thenAnswer(
      (_) async => WeightReading(
        weightKg: 12.5,
        readAt: DateTime(2026, 10, 30),
        isStable: true,
      ),
    );
    LocaleService.instance.setMessages({
      'goods_receive.line': 'L',
      'goods_receive.scale': 'S',
      'goods_receive.printer': 'P',
    });
  });

  tearDown(() async {
    LocaleService.instance.clear();
    await getIt.reset();
  });

  testWidgets('warns for the first incomplete receive step', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      BlocProvider(
        create: (_) => GoodsReceiveBloc(goodsRepository),
        child: MaterialApp(
          builder: BotToastInit(),
          navigatorObservers: [BotToastNavigatorObserver()],
          home: const GoodsReceivePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final steps = <(String, Future<void> Function())>[
      ('กรุณาสแกน Cart ID', () => scanCart(tester)),
      ('กรุณาเลือกชนิด Item', () => selectDropdown(tester, 0, 'Poultry')),
      ('กรุณาเลือกกลุ่ม Item', () => selectDropdown(tester, 1, 'Breast')),
      ('กรุณาเลือกสินค้า', () => selectDropdown(tester, 2, 'Whole chicken')),
      ('กรุณาเลือก SKU สินค้า', () => tester.tap(find.text('Chicken'))),
      (
        'กรุณาเลือก Grade Item',
        () => tester.tap(find.widgetWithText(ChoiceChip, 'A')),
      ),
      ('กรุณาเลือก Packaging', () async {}),
    ];
    final grade = find.widgetWithText(ChoiceChip, 'A');
    final packaging = find.widgetWithText(ChoiceChip, '5 kg (5 kg)');
    for (final (index, (warning, completeStep)) in steps.indexed) {
      for (var dropdownIndex = 0; dropdownIndex < 3; dropdownIndex++) {
        final field = tester.widget<DropdownButtonFormField<String>>(
          dropdowns.at(dropdownIndex),
        );
        expect(field.onChanged, index > dropdownIndex ? isNotNull : isNull);
      }
      expect(find.text('Chicken'), index >= 4 ? findsOneWidget : findsNothing);
      expect(
        tester.widget<ChoiceChip>(grade).onSelected,
        index >= 5 ? isNotNull : isNull,
      );
      expect(
        tester.widget<ChoiceChip>(packaging).onSelected,
        index >= 6 ? isNotNull : isNull,
      );
      await tester.tap(find.text('9. ยืนยันการ Print'));
      await tester.pumpAndSettle();
      expect(find.text(warning).hitTestable(), findsAtLeastNWidgets(1));
      verifyNever(() => goodsRepository.receive(any()));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await completeStep();
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    'reloads grade options on entry and unlocks them after SKU selection',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var grades = const [ReceiveCatalogOption(id: 'A', name: 'Original A')];
      when(() => goodsRepository.fetchSetup(deviceId: '')).thenAnswer(
        (_) async => GoodsReceiveSetup(
          station: setup.station,
          skus: setup.skus,
          packagings: setup.packagings,
          itemTypes: setup.itemTypes,
          itemGroups: setup.itemGroups,
          products: setup.products,
          grades: grades,
        ),
      );

      Future<void> openPage() async {
        await tester.pumpWidget(
          BlocProvider(
            create: (_) => GoodsReceiveBloc(goodsRepository),
            child: const MaterialApp(home: GoodsReceivePage()),
          ),
        );
        await tester.pumpAndSettle();
      }

      await openPage();
      final original = find.widgetWithText(ChoiceChip, 'Original A');
      expect(tester.widget<ChoiceChip>(original).onSelected, isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      grades = const [
        ReceiveCatalogOption(id: 'E', name: 'Extra grade'),
        ReceiveCatalogOption(id: 'A', name: 'Updated A'),
      ];
      await openPage();

      final updated = find.widgetWithText(ChoiceChip, 'Updated A');
      final extra = find.widgetWithText(ChoiceChip, 'Extra grade');
      expect(original, findsNothing);
      expect(
        tester.getCenter(extra).dx,
        lessThan(tester.getCenter(updated).dx),
      );
      expect(tester.widget<ChoiceChip>(updated).onSelected, isNull);
      expect(tester.widget<ChoiceChip>(extra).onSelected, isNull);

      await selectProduct(tester);
      expect(tester.widget<ChoiceChip>(updated).onSelected, isNull);
      await tester.tap(find.text('Chicken'));
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(extra).onSelected, isNotNull);
      await tester.tap(updated);
      await tester.pumpAndSettle();

      expect(tester.widget<ChoiceChip>(updated).selected, isTrue);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '5 kg (5 kg)'))
            .onSelected,
        isNotNull,
      );
    },
  );

  testWidgets('filters SKUs and blocks proceeding when grade does not match', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    when(() => goodsRepository.fetchSetup(deviceId: '')).thenAnswer(
      (_) async => GoodsReceiveSetup(
        station: setup.station,
        packagings: setup.packagings,
        grades: const [
          ReceiveCatalogOption(id: 'A', name: 'A'),
          ReceiveCatalogOption(id: 'B', name: 'B'),
          ReceiveCatalogOption(id: 'C', name: 'C'),
          ReceiveCatalogOption(id: 'D', name: 'D'),
        ],
        products: const [
          ReceiveCatalogOption(
            id: 'breast',
            name: 'Chicken breast',
            parentId: 'Breast',
          ),
        ],
        skus: const [
          ReceiveSku(
            id: '1',
            code: '1',
            name: 'Breast A',
            itemType: 'Chicken',
            itemGroup: 'Breast',
            productId: 'breast',
            grade: 'A',
          ),
          ReceiveSku(
            id: '2',
            code: '2',
            name: 'Breast B',
            itemType: 'Chicken',
            itemGroup: 'Breast',
            productId: 'breast',
            grade: 'B',
          ),
          ReceiveSku(
            id: '3',
            code: '3',
            name: 'Wings A',
            itemType: 'Chicken',
            itemGroup: 'Wings',
            grade: 'A',
          ),
          ReceiveSku(
            id: '4',
            code: '4',
            name: 'Pork A',
            itemType: 'Pork',
            itemGroup: 'Cuts',
            grade: 'A',
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      BlocProvider(
        create: (_) => GoodsReceiveBloc(goodsRepository),
        child: MaterialApp(
          builder: BotToastInit(),
          navigatorObservers: [BotToastNavigatorObserver()],
          home: const GoodsReceivePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in [
      '1. Scan Cart ID',
      '2. เลือกชนิด Item',
      '3. เลือกกลุ่ม Item',
      '4. เลือกสินค้า',
      '5. เลือก SKU สินค้า',
      '6. เลือก Grade Item',
      '7. เลือก Packaging',
      '8. ชั่งน้ำหนัก',
      '9. ยืนยันการ Print',
      '10. Close Order',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(
      tester.getCenter(find.text('9. ยืนยันการ Print')).dx,
      lessThan(tester.getCenter(find.text('10. Close Order')).dx),
    );
    await scanCart(tester);
    await selectDropdown(tester, 0, 'Chicken');
    expect(find.text('Pork A'), findsNothing);
    expect(find.text('Wings A'), findsNothing);

    await selectDropdown(tester, 1, 'Breast');
    expect(find.text('Breast A'), findsNothing);
    await selectDropdown(tester, 2, 'Chicken breast');
    expect(find.text('Wings A'), findsNothing);
    expect(find.text('Breast A'), findsOneWidget);

    await tester.tap(find.text('Breast B'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'C'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'D'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'D'));
    await tester.pumpAndSettle();

    expect(
      find.text('Grade D ไม่ตรงกับ SKU 2 กรุณาเลือก Grade ให้ตรงกับสินค้า'),
      findsOneWidget,
    );
    expect(find.text('Breast B'), findsOneWidget);
    final packaging = find.widgetWithText(ChoiceChip, '5 kg (5 kg)');
    final printButton = find.widgetWithText(CustomButton, '9. ยืนยันการ Print');
    expect(tester.widget<ChoiceChip>(packaging).onSelected, isNull);
    expect(tester.widget<CustomButton>(printButton).onPressed, isNull);
    verifyNever(() => goodsRepository.receive(any()));

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'B'));
    await tester.pumpAndSettle();
    expect(find.text('Breast A'), findsOneWidget);
    expect(find.text('Breast B'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(packaging).onSelected, isNotNull);
    expect(
      tester.getTopLeft(find.text('5 kg (5 kg)')).dy,
      lessThan(tester.getTopLeft(find.byIcon(Icons.scale_rounded)).dy),
    );

    await tester.tap(packaging);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Breast A'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'B')).selected,
      isFalse,
    );
    expect(tester.widget<ChoiceChip>(packaging).selected, isFalse);
    expect(tester.widget<ChoiceChip>(packaging).onSelected, isNull);
  });

  testWidgets('lists products by group and only displays linked SKUs', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    when(() => goodsRepository.fetchSetup(deviceId: '')).thenAnswer(
      (_) async => GoodsReceiveSetup(
        station: setup.station,
        packagings: setup.packagings,
        itemTypes: const [
          ReceiveCatalogOption(
            id: 'type',
            name: 'Poultry',
            parentId: 'category',
          ),
          ReceiveCatalogOption(
            id: 'other-type',
            name: 'Pork',
            parentId: 'other-category',
          ),
        ],
        itemGroups: const [
          ReceiveCatalogOption(
            id: 'group',
            name: 'Whole birds',
            parentId: 'category',
          ),
          ReceiveCatalogOption(
            id: 'other-group',
            name: 'Pork cuts',
            parentId: 'other-category',
          ),
        ],
        products: const [
          ReceiveCatalogOption(
            id: 'product-1',
            name: 'Whole chicken',
            parentId: 'group',
          ),
          ReceiveCatalogOption(
            id: 'product-2',
            name: 'No SKU mapping',
            parentId: 'group',
          ),
          ReceiveCatalogOption(
            id: 'product-3',
            name: 'Different group product',
            parentId: 'other-group',
          ),
        ],
        skus: const [
          ReceiveSku(
            id: '1',
            code: 'FG001',
            name: 'Whole chicken 5 kg',
            categoryId: 'category',
            subCategoryId: 'group',
            productId: 'product-1',
          ),
          ReceiveSku(
            id: '2',
            code: 'FG002',
            name: 'Unmapped SKU',
            categoryId: 'category',
            subCategoryId: 'group',
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      BlocProvider(
        create: (_) => GoodsReceiveBloc(goodsRepository),
        child: const MaterialApp(home: GoodsReceivePage()),
      ),
    );
    await tester.pumpAndSettle();

    await scanCart(tester);
    await selectDropdown(tester, 0, 'Poultry');
    await tester.tap(dropdowns.at(1));
    await tester.pumpAndSettle();
    expect(find.text('Pork cuts'), findsNothing);
    await tester.tap(find.text('Whole birds').last);
    await tester.pumpAndSettle();
    await tester.tap(dropdowns.at(2));
    await tester.pumpAndSettle();
    expect(find.text('Different group product'), findsNothing);
    await tester.tap(find.text('Whole chicken').last);
    await tester.pumpAndSettle();
    expect(find.text('Whole chicken 5 kg'), findsOneWidget);
    expect(find.text('Unmapped SKU'), findsNothing);

    await tester.tap(dropdowns.at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No SKU mapping').last);
    await tester.pumpAndSettle();
    expect(find.text('ไม่พบ SKU ที่ตรงกับรายการที่เลือก'), findsOneWidget);

    await selectDropdown(tester, 0, 'Pork');
    for (final index in [1, 2]) {
      expect(
        tester
            .widget<DropdownButtonFormField<String>>(dropdowns.at(index))
            .initialValue,
        isNull,
      );
    }
    expect(
      tester.widget<DropdownButtonFormField<String>>(dropdowns.at(2)).onChanged,
      isNull,
    );
  });

  testWidgets('keeps the receive inputs across weighings until order closes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var weightKg = 12.5;
    var sample = 0;
    when(
      () => goodsRepository.readWeight(
        scaleId: 'S01',
        scaleIp: mapping.scaleIp,
        scalePort: mapping.scalePort,
      ),
    ).thenAnswer(
      (_) async => WeightReading(
        weightKg: weightKg,
        readAt: DateTime(2026, 10, 30, 0, 0, sample++),
        isStable: true,
      ),
    );
    final requests = <GoodsReceiveRequest>[];
    when(() => goodsRepository.receive(any())).thenAnswer((invocation) async {
      final request =
          invocation.positionalArguments.single as GoodsReceiveRequest;
      requests.add(request);
      return GoodsReceiveLabel.fromJson({'label_id': '${requests.length}'});
    });
    when(
      () => goodsRepository.closeLatestOrder(scaleMappingId: 'S01'),
    ).thenAnswer((_) async => 'Order closed');

    await tester.pumpWidget(
      BlocProvider(
        create: (_) => GoodsReceiveBloc(goodsRepository),
        child: MaterialApp(
          builder: BotToastInit(),
          navigatorObservers: [BotToastNavigatorObserver()],
          home: const GoodsReceivePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cart = find.byType(EditableText);
    final grade = find.widgetWithText(ChoiceChip, 'A');
    final packaging = find.widgetWithText(ChoiceChip, '5 kg (5 kg)');
    final printButton = find.widgetWithText(CustomButton, '9. ยืนยันการ Print');
    await selectProduct(tester);
    await tester.tap(find.text('Chicken'));
    await tester.pump();
    await tester.tap(grade);
    await tester.pump();
    await tester.tap(packaging);
    await tester.pumpAndSettle();

    await tester.tap(printButton);
    await tester.pumpAndSettle();
    expect(requests.map((request) => request.weightKg), [12.5]);
    expect(tester.widget<EditableText>(cart).controller.text, 'CART-001');
    expect(tester.widget<EditableText>(cart).readOnly, isTrue);
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(dropdowns.at(0))
          .initialValue,
      'type',
    );
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(dropdowns.at(1))
          .initialValue,
      'group',
    );
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(dropdowns.at(2))
          .initialValue,
      'product',
    );
    expect(tester.widget<ChoiceChip>(grade).selected, isTrue);
    expect(tester.widget<ChoiceChip>(packaging).selected, isTrue);
    expect(tester.widget<CustomButton>(printButton).onPressed, isNull);

    // Another positive sample must not allow printing until the scale is empty.
    weightKg = 13.25;
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(tester.widget<CustomButton>(printButton).onPressed, isNull);

    weightKg = 0;
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(tester.widget<CustomButton>(printButton).onPressed, isNull);
    weightKg = 13.25;
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(tester.widget<CustomButton>(printButton).onPressed, isNotNull);
    await tester.tap(printButton);
    await tester.pumpAndSettle();

    expect(requests.map((request) => request.weightKg), [12.5, 13.25]);
    expect(requests.map((request) => request.cartId), ['CART-001', 'CART-001']);
    expect(requests.map((request) => request.skuId), ['1', '1']);
    expect(requests.map((request) => request.packagingId), ['PK5', 'PK5']);
    expect(requests.map((request) => request.traceId).toSet(), hasLength(2));

    await tester.tap(find.text('10. Close Order'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'ยืนยัน'));
    await tester.pumpAndSettle();
    verify(
      () => goodsRepository.closeLatestOrder(scaleMappingId: 'S01'),
    ).called(1);
    expect(tester.widget<EditableText>(cart).controller.text, isEmpty);
    expect(tester.widget<EditableText>(cart).readOnly, isFalse);
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(dropdowns.at(0))
          .initialValue,
      isNull,
    );
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(dropdowns.at(1))
          .initialValue,
      isNull,
    );
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(dropdowns.at(2))
          .initialValue,
      isNull,
    );
    expect(tester.widget<ChoiceChip>(grade).selected, isFalse);
    expect(tester.widget<ChoiceChip>(packaging).selected, isFalse);

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('shows station details only when the app bar action is tapped', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      BlocProvider(
        create: (_) => GoodsReceiveBloc(goodsRepository),
        child: const MaterialApp(home: GoodsReceivePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Scale 1'), findsNothing);
    expect(find.text('กรุณาเลือกสินค้า'), findsOneWidget);

    await tester.tap(find.byTooltip('ข้อมูลจุดชั่ง'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Line 1'), findsOneWidget);
    expect(find.text('Scale 1'), findsOneWidget);
    expect(find.text('Printer 1'), findsOneWidget);
    expect(find.text('10.60.61.62:4660'), findsOneWidget);
    expect(find.text('10.60.10.135'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'ปิด'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Scale 1'), findsNothing);
    expect(find.text('กรุณาเลือกสินค้า'), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
  });

  testWidgets('uses scanner-only Cart ID input without a soft keyboard', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      BlocProvider(
        create: (_) => GoodsReceiveBloc(goodsRepository),
        child: const MaterialApp(home: GoodsReceivePage()),
      ),
    );
    await tester.pumpAndSettle();

    final cartField = tester.widget<EditableText>(find.byType(EditableText));
    expect(cartField.keyboardType, TextInputType.none);
    expect(cartField.focusNode.hasFocus, isTrue);

    await tester.enterText(find.byType(EditableText), 'CART-001');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 100));

    expect(cartField.controller.text, 'CART-001');
  });

  testWidgets('shows an empty image slot when the SKU has no database image', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      BlocProvider(
        create: (_) => GoodsReceiveBloc(goodsRepository),
        child: const MaterialApp(home: GoodsReceivePage()),
      ),
    );
    await tester.pumpAndSettle();
    await selectProduct(tester);

    expect(
      find.byKey(const Key('goods-receive-sku-image-empty-1')),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.inventory_2_rounded), findsNothing);
  });

  testWidgets('starts reading the configured scale when the page opens', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      BlocProvider(
        create: (_) => GoodsReceiveBloc(goodsRepository),
        child: const MaterialApp(home: GoodsReceivePage()),
      ),
    );
    await tester.pumpAndSettle();

    verify(
      () => goodsRepository.readWeight(
        scaleId: 'S01',
        scaleIp: mapping.scaleIp,
        scalePort: mapping.scalePort,
      ),
    ).called(1);
    expect(find.text('12.50 kg'), findsOneWidget);
    expect(find.text('อ่านน้ำหนักจากเครื่องชั่ง'), findsNothing);
  });

  testWidgets('keeps reading and displays a changed scale weight', (
    tester,
  ) async {
    var readCount = 0;
    when(
      () => goodsRepository.readWeight(
        scaleId: 'S01',
        scaleIp: mapping.scaleIp,
        scalePort: mapping.scalePort,
      ),
    ).thenAnswer((_) async {
      readCount++;
      return WeightReading(
        weightKg: readCount == 1 ? 12.5 : 13.75,
        readAt: DateTime(2026, 10, 30, 0, 0, readCount),
        isStable: true,
      );
    });
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      BlocProvider(
        create: (_) => GoodsReceiveBloc(goodsRepository),
        child: const MaterialApp(home: GoodsReceivePage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('12.50 kg'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(readCount, 2);
    expect(find.text('13.75 kg'), findsOneWidget);
  });

  testWidgets('displays zero after the item is removed from the scale', (
    tester,
  ) async {
    var readCount = 0;
    when(
      () => goodsRepository.readWeight(
        scaleId: 'S01',
        scaleIp: mapping.scaleIp,
        scalePort: mapping.scalePort,
      ),
    ).thenAnswer((_) async {
      readCount++;
      return WeightReading(
        weightKg: readCount == 1 ? 0.2 : 0,
        readAt: DateTime(2026, 10, 30, 0, 0, readCount),
        isStable: true,
      );
    });
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      BlocProvider(
        create: (_) => GoodsReceiveBloc(goodsRepository),
        child: const MaterialApp(home: GoodsReceivePage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('0.20 kg'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(readCount, 2);
    expect(find.text('0.00 kg'), findsOneWidget);
  });

  testWidgets('scrolls the SKU grid beyond the first four items', (
    tester,
  ) async {
    final manySkus = List.generate(
      8,
      (index) => ReceiveSku(
        id: '${index + 1}',
        code: 'FG${index + 1}',
        name: 'SKU ${index + 1}',
        categoryId: 'category',
        subCategoryId: 'group',
        productId: 'product',
      ),
    );
    when(() => goodsRepository.fetchSetup(deviceId: '')).thenAnswer(
      (_) async => GoodsReceiveSetup(
        station: setup.station,
        skus: manySkus,
        packagings: setup.packagings,
        itemTypes: setup.itemTypes,
        itemGroups: setup.itemGroups,
        products: setup.products,
      ),
    );

    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      BlocProvider(
        create: (_) => GoodsReceiveBloc(goodsRepository),
        child: const MaterialApp(home: GoodsReceivePage()),
      ),
    );
    await tester.pumpAndSettle();
    await selectProduct(tester);

    expect(find.text('SKU 8'), findsNothing);
    await tester.drag(
      find.byKey(const Key('goods-receive-sku-grid')),
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();

    expect(find.text('SKU 8'), findsOneWidget);
  });
}
