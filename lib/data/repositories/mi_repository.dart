import '../models/mi_model.dart';
import 'movilidad_db_repository.dart';

/// Catálogo de transportes de movilidad integrada.
///
/// Los datos viven en la base SQLite empaquetada; este repositorio conserva la
/// API que consume la pantalla del selector.
class MiRepository {
  Future<List<TransportsModel>> loadTransports({
    required bool showLineNamesInMessage,
    required bool showInstitutionsName,
  }) {
    return MovilidadDbRepository.instance.loadTransports(
      showLineNamesInMessage: showLineNamesInMessage,
      showInstitutionsName: showInstitutionsName,
    );
  }

  Future<LinesModel> loadLineDirection({
    required LinesModel line,
    required int direction,
    required bool showInstitutionsName,
  }) {
    return MovilidadDbRepository.instance.loadLineDirection(
      line: line,
      direction: direction,
      showInstitutionsName: showInstitutionsName,
    );
  }
}
