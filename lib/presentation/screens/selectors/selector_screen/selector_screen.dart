import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/config/shake/shake_actions.dart';
import 'package:anuncia_mi_llegada/data/models/history_items.dart';
import 'package:anuncia_mi_llegada/data/models/mi_model.dart';
import 'package:anuncia_mi_llegada/data/repositories/mi_repository.dart';
import 'package:anuncia_mi_llegada/presentation/screens/screens.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/layouts/selector_screen_layout.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/selector/selector_widget.dart';
import 'package:anuncia_mi_llegada/theme/app_theme.dart';
import 'package:anuncia_mi_llegada/utils/send_message_helper.dart';
import 'package:anuncia_mi_llegada/utils/station_message_helper.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

//Mapea del nombre del transporte con su categoría exacta
String _transportCategory(String transportName) {
  const categories = <String, String>{
    'Metro': 'METRO',
    'Metrobús': 'METROBÚS',
    'Trolebús': 'TROLEBÚS',
    'Cablebús': 'CABLEBÚS',
    'Mexibús': 'MEXÍBUS',
    'Mexicable': 'MEXICABLE',
    'Tren Ligero': 'TREN LIGERO',
    'Trenes del Valle de México': 'TRENES V.M',
    'Pumabús': 'PUMABÚS',
    'RTP': 'RTP',
    'Corredores Concesionados': 'CORREDORES',
  };
  return categories[transportName] ?? 'UBI.PERSONALIZADA';
}

class SelectorScreen extends StatefulWidget {
  const SelectorScreen({super.key});

  static const name = 'selector_screen';

  @override
  State<SelectorScreen> createState() => _SelectorScreenState();
}

class _SelectorScreenState extends State<SelectorScreen> {
  late Future<List<TransportsModel>> _transportsFuture;

  SelectorStep _step = SelectorStep.transports;
  TransportsModel? _transport;
  LinesModel? _line;
  AvenuesModel? _avenue;
  //Dirección que se está mostrando de la línea actual (0 = ida, 1 = regreso).
  int _direction = 0;
  //Verdadero mientras se carga la otra dirección (deshabilita el botón).
  bool _isReversing = false;

  @override
  void initState() {
    super.initState();
    _loadTransports();
    PreferencesService.willBeShowedLineNamesInMessage.addListener(
      _loadTransports,
    );
    PreferencesService.willBeShowedInstitutionsName.addListener(
      _loadTransports,
    );
    ShakeActions.registerSelectorHandlers(
      ShakeSelectorHandlers(
        canGoBack: () => _step != SelectorStep.transports,
        onBack: _goBack,
        canReset: () => true,
        onReset: _loadTransports,
        canReverse: () =>
            _step == SelectorStep.stations && _line != null && !_isReversing,
        onReverse: _reverseDirection,
      ),
    );
  }

  void _loadTransports() {
    setState(() {
      _step = SelectorStep.transports;
      _transport = null;
      _line = null;
      _avenue = null;
      _direction = 0;
      _isReversing = false;
      _transportsFuture = MiRepository().loadTransports(
        showLineNamesInMessage:
            PreferencesService.willBeShowedLineNamesInMessage.value,
        showInstitutionsName:
            PreferencesService.willBeShowedInstitutionsName.value,
      );
    });
  }

  @override
  //Si se cambian las opciones de mostrar el nombre de la línea o el el nombre de las instituciones, entonces el selector regresará al inicio
  void dispose() {
    PreferencesService.willBeShowedLineNamesInMessage.removeListener(
      _loadTransports,
    );
    PreferencesService.willBeShowedInstitutionsName.removeListener(
      _loadTransports,
    );
    ShakeActions.unregisterSelectorHandlers();
    super.dispose();
  }

  //Selector del transporte
  void _selectTransport(TransportsModel transport) {
    setState(() {
      _transport = transport;
      _line = null;
      _avenue = null;
      _direction = 0;
      _step = SelectorStep.lines;
    });
  }

  //Selector de la línea
  void _selectLine(LinesModel line) {
    setState(() {
      _line = line;
      _avenue = null;
      _direction = 0;
      _step = line.hasAvenues ? SelectorStep.avenues : SelectorStep.stations;
    });
  }

  //Selector de la avenida
  void _selectAvenue(AvenuesModel avenue) {
    setState(() {
      _avenue = avenue;
      _step = SelectorStep.stations;
    });
  }

  //Invierte la dirección de la línea actual (ida <-> regreso). En las líneas
  //simétricas la vuelta es la ida en orden inverso.
  Future<void> _reverseDirection() async {
    final line = _line;
    if (line == null || _isReversing) return;

    final newDirection = _direction == 0 ? 1 : 0;
    setState(() => _isReversing = true);

    try {
      final reversed = await MiRepository().loadLineDirection(
        line: line,
        direction: newDirection,
        showInstitutionsName:
            PreferencesService.willBeShowedInstitutionsName.value,
      );
      if (!mounted) return;

      setState(() {
        _line = reversed;
        _direction = newDirection;
        _isReversing = false;

        //La avenida elegida puede no existir en la otra dirección: si es así,
        //regresamos al paso de avenidas para que el usuario elija de nuevo.
        final avenue = _avenue;
        if (avenue != null) {
          final match = _avenueByName(reversed.avenues, avenue.name);
          if (match == null) {
            _avenue = null;
            _step = SelectorStep.avenues;
          } else {
            _avenue = match;
          }
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _isReversing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo invertir la dirección: $error')),
      );
    }
  }

  AvenuesModel? _avenueByName(List<AvenuesModel> avenues, String name) {
    for (final avenue in avenues) {
      if (avenue.name == name) return avenue;
    }
    return null;
  }

  //Retroceder
  void _goBack() {
    setState(() {
      switch (_step) {
        case SelectorStep.stations:
          _step = (_line?.hasAvenues ?? false)
              ? SelectorStep.avenues
              : SelectorStep.lines;
        case SelectorStep.avenues:
          _step = SelectorStep.lines;
        case SelectorStep.lines || SelectorStep.transports:
          _step = SelectorStep.transports;
      }
    });
  }

  // Envía el mensaje cuando solo se menciona el nombre de la línea
  Future<void> _sendLineOnlyMessage(LinesModel line) async {
    final messageBody = PreferencesService.messageBody.value;
    final namesInLowerCase = line.lineNameInMessage.toLowerCase();
    final whichLineDIdYouChoosed =
        (namesInLowerCase.startsWith('tren') ||
            namesInLowerCase.startsWith('suburbano') ||
            namesInLowerCase.startsWith('insurgente') ||
            namesInLowerCase.startsWith('servicio'))
        ? 'el'
        : 'la';

    final mensajeFinal =
        '$messageBody $whichLineDIdYouChoosed ${line.lineNameInMessage}';

    final result = await SendMessageHelper.sendMessage(mensajeFinal);

    if (result == SendMessageResult.success) {
      final newHistoryItem = HistoryItems(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        stationName: line.lineNameInMessage,
        transportAndLineName:
            'Transporte: ${_transport?.name ?? ''} - ${line.name}',
        transportName: _transport?.name ?? '',
        lineName: line.name,
        category: 'LÍNEAS',
        messageTime: DateTime.now(),
      );
      await PreferencesService.saveToHistoryItems(newHistoryItem);
    } else if (mounted) {
      await SendMessageHelper.showSendMessageError(context, result);
    }
  }

  // Envía el mensaje cuando se selecciona una estación o parada
  Future<void> _sendStationMessage(LinesModel line, String station) async {
    final mensajeFinal = buildStationMessage(
      messageBody: PreferencesService.messageBody.value,
      stationName: station,
      showTransportName:
          PreferencesService.willBeShowedTransportName.value,
      transportName: _transport?.name,
      lineName: line.name,
    );

    final result = await SendMessageHelper.sendMessage(mensajeFinal);

    if (result == SendMessageResult.success) {
      final newHistoryItem = HistoryItems(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        stationName: station,
        transportAndLineName:
            'Transporte: ${_transport?.name ?? ''} - ${line.name}',
        transportName: _transport?.name ?? '',
        lineName: line.name,
        category: _transportCategory(_transport?.name ?? ''),
        messageTime: DateTime.now(),
      );
      await PreferencesService.saveToHistoryItems(newHistoryItem);
    } else if (mounted) {
      await SendMessageHelper.showSendMessageError(context, result);
    }
  }

  //Construcción de la pantalla
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      //Implementación del backgroundColor
      backgroundColor: Colors.transparent,
      body: ValueListenableBuilder<ThemeMode>(
        valueListenable: isTrueDarkMode,
        builder: (context, themeMode, _) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
            decoration: BoxDecoration(
              color: isDark ? null : AppTheme.backgroundColorLM,
              gradient: isDark ? AppTheme.backgroundColorDM : null,
            ),
            //-------------------------------------
            child: SelectorScreenLayout(
              /* Return Button: */ showReturnButton:
                  _step != SelectorStep.transports,
              onReturnTap: _goBack,
              //------------------
              selector: FutureBuilder<List<TransportsModel>>(
                future: _transportsFuture,
                builder: (context, snapshot) {
                  //Indicador de progreso de carga del selector
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const SizedBox(
                      width: 340,
                      height: double.infinity,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  //---------------------------------------------

                  //Captura de errores
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'No se supone que debería de haber esto ;( : ${snapshot.error}',
                      ),
                    );
                  }
                  //-------------------

                  final transports = snapshot.data ?? [];
                  //SelectorWidget
                  return SelectorWidget(
                    step: _step,
                    transports: transports,
                    transport: _transport,
                    line: _line,
                    avenue: _avenue,
                    direction: _direction,
                    isReversing: _isReversing,
                    onReverse: _reverseDirection,
                    onTransportSelected: _selectTransport,
                    onLineSelected: _selectLine,
                    onAvenueSelected: _selectAvenue,
                    onCustomLocationTap: () =>
                        context.pushNamed(CustomLocationScreen.name),
                    onLineOnlySelected: _sendLineOnlyMessage,
                    onStationSelected: _sendStationMessage,
                  );
                  //----------------
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
