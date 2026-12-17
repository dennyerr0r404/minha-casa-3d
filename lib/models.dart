import 'dart:math' as math;

/// Gera um id curto e único o bastante para uso local.
String newId() {
  final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final r = math.Random().nextInt(1 << 30).toRadixString(36);
  return '$t$r';
}

double _d(Object? v, [double fallback = 0]) =>
    v is num ? v.toDouble() : fallback;

/// Camada do cômodo na planta.
enum Layer { existente, futuro }

/// De onde veio a medida do cômodo (mostra a precisão ao usuário).
enum MeasureSource { manual, foto, trena, camera, planta }

extension MeasureSourceInfo on MeasureSource {
  String get label => switch (this) {
        MeasureSource.manual => 'Digitada à mão',
        MeasureSource.foto => 'Medida por foto com referência',
        MeasureSource.trena => 'Trena laser',
        MeasureSource.camera => 'Câmera RA',
        MeasureSource.planta => 'Planta importada',
      };

  String get precision => switch (this) {
        MeasureSource.manual => 'Precisão: a da trena usada',
        MeasureSource.foto => 'Precisão: média',
        MeasureSource.trena => 'Precisão: alta',
        MeasureSource.camera => 'Precisão: média a alta',
        MeasureSource.planta => 'Precisão: a do projeto',
      };
}

/// Cômodo retangular. Coordenadas e medidas em metros.
class Room {
  Room({
    required this.id,
    required this.name,
    required this.x,
    required this.y,
    required this.width,
    required this.length,
    this.ceiling = 2.7,
    this.layer = Layer.existente,
    this.source = MeasureSource.manual,
  });

  final String id;
  String name;
  double x;
  double y;

  /// Largura (eixo horizontal da planta), em metros.
  double width;

  /// Comprimento (eixo vertical da planta), em metros.
  double length;

  /// Pé-direito, em metros.
  double ceiling;
  Layer layer;
  MeasureSource source;

  double get area => width * length;
  double get perimeter => 2 * (width + length);
  double get wallArea => perimeter * ceiling;

  bool contains(double px, double py) =>
      px >= x && px <= x + width && py >= y && py <= y + length;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'x': x,
        'y': y,
        'width': width,
        'length': length,
        'ceiling': ceiling,
        'layer': layer.name,
        'source': source.name,
      };

  factory Room.fromJson(Map<String, dynamic> j) => Room(
        id: j['id'] as String,
        name: j['name'] as String? ?? 'Cômodo',
        x: _d(j['x']),
        y: _d(j['y']),
        width: _d(j['width'], 3),
        length: _d(j['length'], 3),
        ceiling: _d(j['ceiling'], 2.7),
        layer: Layer.values.asNameMap()[j['layer']] ?? Layer.existente,
        source:
            MeasureSource.values.asNameMap()[j['source']] ?? MeasureSource.manual,
      );
}

/// Fase da obra (Fundação, Paredes...).
class Phase {
  Phase({required this.id, required this.name});
  final String id;
  String name;

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
  factory Phase.fromJson(Map<String, dynamic> j) =>
      Phase(id: j['id'] as String, name: j['name'] as String? ?? 'Fase');
}

/// Foto da obra. Se x/y existem, ela está presa num ponto da planta (metros).
class PhotoPin {
  PhotoPin({
    required this.id,
    required this.path,
    required this.phaseId,
    required this.takenAt,
    this.x,
    this.y,
    this.roomId,
    this.note = '',
    this.is360 = false,
  });

  final String id;
  final String path;
  String phaseId;
  final DateTime takenAt;
  double? x;
  double? y;
  String? roomId;
  String note;
  bool is360;

  bool get pinned => x != null && y != null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': path,
        'phaseId': phaseId,
        'takenAt': takenAt.toIso8601String(),
        'x': x,
        'y': y,
        'roomId': roomId,
        'note': note,
        'is360': is360,
      };

  factory PhotoPin.fromJson(Map<String, dynamic> j) => PhotoPin(
        id: j['id'] as String,
        path: j['path'] as String,
        phaseId: j['phaseId'] as String? ?? '',
        takenAt: DateTime.tryParse(j['takenAt'] as String? ?? '') ??
            DateTime.now(),
        x: (j['x'] as num?)?.toDouble(),
        y: (j['y'] as num?)?.toDouble(),
        roomId: j['roomId'] as String?,
        note: j['note'] as String? ?? '',
        is360: j['is360'] as bool? ?? false,
      );
}

/// Planta importada (imagem) usada como fundo, já com escala calibrada.
class PlanBackground {
  PlanBackground({
    required this.path,
    required this.widthPx,
    required this.heightPx,
    required this.metersPerPixel,
    this.opacity = 0.6,
    this.visible = true,
  });

  final String path;
  final double widthPx;
  final double heightPx;
  final double metersPerPixel;
  double opacity;
  bool visible;

  double get widthM => widthPx * metersPerPixel;
  double get heightM => heightPx * metersPerPixel;

  Map<String, dynamic> toJson() => {
        'path': path,
        'widthPx': widthPx,
        'heightPx': heightPx,
        'metersPerPixel': metersPerPixel,
        'opacity': opacity,
        'visible': visible,
      };

  factory PlanBackground.fromJson(Map<String, dynamic> j) => PlanBackground(
        path: j['path'] as String,
        widthPx: _d(j['widthPx'], 1),
        heightPx: _d(j['heightPx'], 1),
        metersPerPixel: _d(j['metersPerPixel'], 0.01),
        opacity: _d(j['opacity'], 0.6),
        visible: j['visible'] as bool? ?? true,
      );
}

/// Itens do orçamento. Quantidades saem das medidas dos cômodos.
enum BudgetItem { piso, pintura, rodape }

extension BudgetItemInfo on BudgetItem {
  String get label => switch (this) {
        BudgetItem.piso => 'Piso',
        BudgetItem.pintura => 'Pintura das paredes',
        BudgetItem.rodape => 'Rodapé',
      };
  String get unit => switch (this) {
        BudgetItem.piso => 'm²',
        BudgetItem.pintura => 'm²',
        BudgetItem.rodape => 'm',
      };
}

class Project {
  Project({
    required this.id,
    required this.name,
    required this.rooms,
    required this.photos,
    required this.phases,
    required this.createdAt,
    this.background,
    this.lossPercent = 10,
    Map<String, double>? prices,
  }) : prices = prices ?? {};

  final String id;
  String name;
  final List<Room> rooms;
  final List<PhotoPin> photos;
  final List<Phase> phases;
  final DateTime createdAt;
  PlanBackground? background;

  /// Perda de piso, em %.
  double lossPercent;

  /// Preço por unidade de cada item do orçamento (chave = BudgetItem.name).
  final Map<String, double> prices;

  factory Project.create(String name) => Project(
        id: newId(),
        name: name,
        rooms: [],
        photos: [],
        createdAt: DateTime.now(),
        phases: [
          for (final n in const [
            'Fundação',
            'Paredes',
            'Instalações (antes de fechar)',
            'Reboco',
            'Acabamento',
          ])
            Phase(id: newId(), name: n),
        ],
      );

  Room? roomById(String? id) {
    if (id == null) return null;
    for (final r in rooms) {
      if (r.id == id) return r;
    }
    return null;
  }

  Phase? phaseById(String id) {
    for (final p in phases) {
      if (p.id == id) return p;
    }
    return null;
  }

  Iterable<Room> roomsIn(Layer layer) => rooms.where((r) => r.layer == layer);

  double areaOf(Layer layer) =>
      roomsIn(layer).fold(0.0, (sum, r) => sum + r.area);

  /// Cômodo que contém o ponto (o último desenhado ganha).
  Room? roomAt(double x, double y) {
    for (final r in rooms.reversed) {
      if (r.contains(x, y)) return r;
    }
    return null;
  }

  /// Quantidade de um item do orçamento para um conjunto de cômodos.
  static double quantity(BudgetItem item, Iterable<Room> rooms, double loss) {
    switch (item) {
      case BudgetItem.piso:
        final a = rooms.fold(0.0, (s, r) => s + r.area);
        return a * (1 + loss / 100);
      case BudgetItem.pintura:
        return rooms.fold(0.0, (s, r) => s + r.wallArea);
      case BudgetItem.rodape:
        return rooms.fold(0.0, (s, r) => s + r.perimeter);
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'rooms': rooms.map((r) => r.toJson()).toList(),
        'photos': photos.map((p) => p.toJson()).toList(),
        'phases': phases.map((p) => p.toJson()).toList(),
        'background': background?.toJson(),
        'lossPercent': lossPercent,
        'prices': prices,
      };

  factory Project.fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> list(String k) =>
        ((j[k] as List?) ?? const []).cast<Map<String, dynamic>>();
    final rawPrices = (j['prices'] as Map?) ?? const {};
    return Project(
      id: j['id'] as String,
      name: j['name'] as String? ?? 'Projeto',
      createdAt:
          DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
      rooms: list('rooms').map(Room.fromJson).toList(),
      photos: list('photos').map(PhotoPin.fromJson).toList(),
      phases: list('phases').map(Phase.fromJson).toList(),
      background: j['background'] == null
          ? null
          : PlanBackground.fromJson(j['background'] as Map<String, dynamic>),
      lossPercent: _d(j['lossPercent'], 10),
      prices: {
        for (final e in rawPrices.entries)
          if (e.value is num) e.key as String: (e.value as num).toDouble(),
      },
    );
  }
}
