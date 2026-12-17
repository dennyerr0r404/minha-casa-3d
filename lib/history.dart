/// Histórico para desfazer e refazer alterações do projeto atual.
///
/// Guarda "fotografias" do projeto (JSON) em vez de cada operação: é
/// simples, funciona com qualquer tela e não depende de cada botão saber
/// se desfazer. Alterações seguidas (arrastar um cômodo, digitar uma
/// medida) viram um passo só, porque o [AppStore] só registra depois de
/// uma pequena pausa.
class ProjectHistory {
  ProjectHistory({this.limit = 40});

  /// Quantos passos guardar para trás.
  final int limit;

  final List<String> _undo = [];
  final List<String> _redo = [];
  String? _base;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  int get undoCount => _undo.length;
  int get redoCount => _redo.length;

  /// Começa do zero a partir de [state] (ao abrir ou trocar de projeto).
  void reset(String state) {
    _undo.clear();
    _redo.clear();
    _base = state;
  }

  /// Registra o estado atual. Devolve true se ele mudou desde o último
  /// registro (vira um passo que pode ser desfeito).
  bool record(String state) {
    final base = _base;
    if (base == null) {
      _base = state;
      return false;
    }
    if (state == base) return false;
    _undo.add(base);
    if (_undo.length > limit) _undo.removeAt(0);
    _redo.clear();
    _base = state;
    return true;
  }

  /// Volta um passo. [current] é o estado de agora (pode ter alterações
  /// ainda não registradas). Devolve o estado a aplicar, ou null.
  String? undo(String current) {
    record(current);
    if (_undo.isEmpty) return null;
    _redo.add(_base!);
    _base = _undo.removeLast();
    return _base;
  }

  /// Refaz um passo desfeito. Devolve o estado a aplicar, ou null.
  String? redo(String current) {
    record(current);
    if (_redo.isEmpty) return null;
    _undo.add(_base!);
    _base = _redo.removeLast();
    return _base;
  }
}
