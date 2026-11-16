import 'dart:math' as math;
import 'dart:ui';

import 'package:anuncia_mi_llegada/config/preferences/preferences_service.dart';
import 'package:anuncia_mi_llegada/data/models/mi_model.dart';
import 'package:anuncia_mi_llegada/presentation/widgets/buttons/reverse_button.dart';
import 'package:anuncia_mi_llegada/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inner_shadow/flutter_inner_shadow.dart';

/// Pasos del flujo de selección que muestra el selector.
enum SelectorStep { transports, lines, avenues, stations }

class _StaggeredFadeIn extends StatefulWidget {
  const _StaggeredFadeIn({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_StaggeredFadeIn> createState() => _StaggeredFadeInState();
}

class _StaggeredFadeInState extends State<_StaggeredFadeIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    final start = (widget.index * 0.08).clamp(0.0, 0.6);
    _opacity = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, 1.0, curve: Curves.easeOut),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(opacity: _opacity, child: widget.child);
  }
}

/// Selector reutilizable que muestra los títulos y las opciones del flujo
/// de selección (transportes, líneas, avenidas y estaciones).
class SelectorWidget extends StatelessWidget {
  final SelectorStep step;
  final List<TransportsModel> transports;
  final TransportsModel? transport;
  final LinesModel? line;
  final AvenuesModel? avenue;

  /// Dirección actual de la línea (0 = ida, 1 = regreso).
  final int direction;

  /// Mientras se carga la otra dirección, el botón de reversa queda deshabilitado.
  final bool isReversing;

  /// Invierte la dirección de la línea actual. Si es nulo no se muestra el botón.
  final VoidCallback? onReverse;

  final ValueChanged<TransportsModel> onTransportSelected;
  final ValueChanged<LinesModel> onLineSelected;
  final ValueChanged<AvenuesModel> onAvenueSelected;
  final VoidCallback onCustomLocationTap;
  final ValueChanged<LinesModel> onLineOnlySelected;
  final void Function(LinesModel line, String station) onStationSelected;

  final double glassContainerWidth;
  final double orangePadding;
  final double listContentPadding;
  final double dividerWidthModifier;

  const SelectorWidget({
    super.key,
    required this.step,
    required this.transports,
    required this.transport,
    required this.line,
    required this.avenue,
    this.direction = 0,
    this.isReversing = false,
    this.onReverse,
    required this.onTransportSelected,
    required this.onLineSelected,
    required this.onAvenueSelected,
    required this.onCustomLocationTap,
    required this.onLineOnlySelected,
    required this.onStationSelected,
    this.glassContainerWidth = 320,
    this.orangePadding = 20,
    this.listContentPadding = 5,
    this.dividerWidthModifier = 9,
  });

  //Tamaño de diseño del selector (contenedor naranja). Si el espacio
  //disponible es menor, el selector se adapta a él en lugar de desbordarse.
  static const double _designHeight = 386;
  //Distancia entre el borde superior del contenedor naranja y el contenedor
  //de vidrio
  static const double _glassTopOffset = 66;
  //Margen inferior del contenedor de vidrio dentro del contenedor naranja
  static const double _glassBottomOffset = 15;
  //Margen horizontal del bloque del título dentro del contenedor naranja.
  static const double _titleHorizontalPadding = 4;

  static const TextStyle _nunitoFamily = TextStyle(
    color: Colors.white,
    height: 1,
    fontFamily: 'Nunito',
    fontSize: 17,
    letterSpacing: 0,
    fontWeight: FontWeight.w700,
  );

  double get _orangeContainerWidth => glassContainerWidth + (orangePadding * 2);

  // Títulos de los selectores
  String get _title {
    switch (step) {
      case SelectorStep.transports:
        return 'Selecciona un \n medio de transporte:';
      case SelectorStep.lines:
        return 'Selecciona la línea o ruta:';
      case SelectorStep.avenues:
        return 'Selecciona la avenida:';
      case SelectorStep.stations:
        return 'Selecciona la estación \no parada:';
    }
  }

  double get _titleTopOffset {
    switch (step) {
      case SelectorStep.transports:
        return 16;
      case SelectorStep.lines:
      case SelectorStep.avenues:
        return 25;
      //En estaciones el título comparte fila con el botón de reversa (más alto
      //que una línea de texto), así que se sube para que quede centrado en el
      //espacio libre sobre el contenedor de vidrio (0-66px) y no pegado a él.
      case SelectorStep.stations:
        return 14;
    }
  }

  //Bloque del título. En el paso de estaciones incluye, junto al título y en la
  //esquina superior derecha, el botón que invierte la dirección de la línea.
  Widget _buildTitle() {
    final title = Text(
      _title,
      textAlign: TextAlign.center,
      style: _nunitoFamily,
    );

    final showReverse = step == SelectorStep.stations && onReverse != null;
    if (!showReverse) {
      return Center(child: title);
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox(width: 60),
        //FittedBox (dentro de Flexible) evita que la fila se desborde si el
        //título es más ancho que el espacio disponible: en ese caso lo encoge
        //en lugar de pintar la franja de overflow.
        Flexible(
          child: FittedBox(fit: BoxFit.scaleDown, child: title),
        ),
        const SizedBox(width: 20),
        ReverseButton(
          direction: direction,
          onTap: onReverse!,
          isBusy: isReversing,
        ),
      ],
    );
  }

  //Pasos de los selectores:
  List<Widget> _listItems() {
    switch (step) {
      //Paso 1: Seleccionar transportes
      case SelectorStep.transports:
        return [
          for (final (index, transport) in transports.indexed)
            _StaggeredFadeIn(
              index: index,
              child: ListTile(
                title: Text(transport.name, style: _nunitoFamily),
                onTap: () => onTransportSelected(transport),
              ),
            ),
          //Opción de usar la ubicación personalizada
          _StaggeredFadeIn(
            index: transports.length,
            child: ListTile(
              title: Text('Usar ubicación personalizada', style: _nunitoFamily),
              trailing: Icon(
                Icons.arrow_forward_ios_rounded,
                color: Colors.white,
              ),
              onTap: onCustomLocationTap,
            ),
          ),
        ];
      //Paso 2: Seleccionar líneas
      case SelectorStep.lines:
        final lines = transport?.lines ?? const <LinesModel>[];
        return [
          for (final (index, line) in lines.indexed)
            _StaggeredFadeIn(
              index: index,
              child: ListTile(
                title: Text(line.name, style: _nunitoFamily),
                onTap: () => onLineSelected(line),
              ),
            ),
        ];
      //Paso 3: Seleccionar avenidas
      case SelectorStep.avenues:
        final avenues = line?.avenues ?? const <AvenuesModel>[];
        return [
          for (final (index, avenue) in avenues.indexed)
            _StaggeredFadeIn(
              index: index,
              child: ListTile(
                title: Text(avenue.name, style: _nunitoFamily),
                onTap: () => onAvenueSelected(avenue),
              ),
            ),
        ];
      //Paso 4: Seleccionar estaciones
      case SelectorStep.stations:
        final currentLine = line!;
        final stationsList = avenue != null
            ? avenue!.stations
            : currentLine.stations;
        final hasLineNameInMessage = currentLine.lineNameInMessage.isNotEmpty;
        final specialTileCount = hasLineNameInMessage ? 1 : 0;

        return [
          if (hasLineNameInMessage)
            _StaggeredFadeIn(
              index: 0,
              child: ListTile(
                //Sugerencia de mostrar el nombre de la línea entre las opciones
                title: Text(
                  'Únicamente mencionar el nombre de la línea',
                  style: _nunitoFamily,
                ),
                onTap: () => onLineOnlySelected(currentLine),
              ),
            ),
          for (final (index, station) in stationsList.indexed)
            _StaggeredFadeIn(
              index: specialTileCount + index,
              child: ListTile(
                title: Text(station, style: _nunitoFamily),
                onTap: () => onStationSelected(currentLine, station),
              ),
            ),
        ];
    }
  }

  Widget _buildShadowContainer({
    required double width,
    required double height,
    required double borderRadius,
    required Decoration decoration,
  }) {
    return InnerShadow(
      shadows: const [
        Shadow(
          color: Color.fromRGBO(255, 255, 255, 40),
          blurRadius: 10,
          offset: Offset(1, 1),
        ),
      ],
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
            width: width,
            height: height,
            decoration: decoration,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: KeyedSubtree(
        key: ValueKey<SelectorStep>(step),
        child: Center(
          child: ValueListenableBuilder<ThemeMode>(
            valueListenable: PreferencesService.isTrueDarkMode,
            builder: (context, themeMode, _) {
              final isDark = Theme.of(context).brightness == Brightness.dark;
              return LayoutBuilder(
                builder: (context, constraints) {
                  //El selector nunca excede el espacio que le da el layout: si el
                  //disponible es menor que su tamaño de diseño (pantallas cortas),
                  //el contenedor de vidrio se reduce en lugar de desbordar la
                  //pantalla.
                  final double containerWidth = constraints.maxWidth.isFinite
                      ? math.min(_orangeContainerWidth, constraints.maxWidth)
                      : _orangeContainerWidth;
                  final double containerHeight = constraints.maxHeight.isFinite
                      ? math.min(_designHeight, constraints.maxHeight)
                      : _designHeight;
                  final double glassWidth = math.min(
                    glassContainerWidth,
                    containerWidth - (orangePadding * 2),
                  );
                  final double glassHeight = math.max(
                    containerHeight - _glassTopOffset - _glassBottomOffset,
                    0,
                  );

                  final listItems = _listItems();

                  return SizedBox(
                    // Contenedor naranja (Orange Container)
                    width: containerWidth,
                    height: containerHeight,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Opacity(
                            opacity: isDark ? 0.23 : 0.87,
                            child: _buildShadowContainer(
                              width: containerWidth,
                              height: containerHeight,
                              borderRadius: 40,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(40),
                                gradient: isDark
                                    ? AppTheme.colorsOfOrangeContainerDM
                                    : AppTheme.colorsOfOrangeContianerLM,
                              ),
                            ),
                          ),
                        ),
                        //Contenedor de vidrio (Glass Container)
                        Positioned(
                          left: 0,
                          right: 0,
                          top: _glassTopOffset,
                          child: Center(
                            child: Opacity(
                              opacity: isDark ? 0.30 : 0.38,
                              child: _buildShadowContainer(
                                width: glassWidth,
                                height: glassHeight,
                                borderRadius: 24,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(24),
                                  color: isDark
                                      ? AppTheme.colorOfGlassContainerDM
                                      : null,
                                  gradient: isDark
                                      ? null
                                      : AppTheme.colorOfGlassContainerLM,
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Lista de elementos (Element's List)
                        Positioned(
                          left: 0,
                          right: 0,
                          top: _glassTopOffset,
                          child: Center(
                            child: SizedBox(
                              width: glassWidth,
                              height: glassHeight,
                              child: Material(
                                type: MaterialType.transparency,
                                child: Theme(
                                  data: Theme.of(context).copyWith(
                                    splashColor: Colors.transparent,
                                    highlightColor: Colors.transparent,
                                  ),
                                  child: DefaultTextStyle(
                                    style: _nunitoFamily,
                                    child: ListView.separated(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: listContentPadding,
                                        vertical: listContentPadding,
                                      ),
                                      physics: const BouncingScrollPhysics(
                                        parent: AlwaysScrollableScrollPhysics(),
                                      ),
                                      itemCount: listItems.length,
                                      separatorBuilder: (context, index) =>
                                          Divider(
                                            color: Colors.white,
                                            thickness: 1.5,
                                            height: 0.7,
                                            indent: dividerWidthModifier / 2,
                                            endIndent: dividerWidthModifier / 2,
                                          ),
                                      itemBuilder: (context, index) =>
                                          listItems[index],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        //Título del selector (Selector's Title)
                        Positioned(
                          left: 0,
                          right: 0,
                          top: _titleTopOffset,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: _titleHorizontalPadding,
                            ),
                            child: _buildTitle(),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
