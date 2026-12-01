import 'campus_map_area.dart';

/// Encuadre provisional basado en las capturas del campus.
/// Los limites son rectangulares alrededor del centro del backend,
/// NO el perimetro real marcado en rojo.
const sanJuanPabloIIArea = CampusMapArea(
  latitudeSpan: 0.0058,
  longitudeSpan: 0.0084,
  minZoom: 17.0,
  maxZoom: 20,
  initialZoom: 17.3,
  pitch: 50,
  bearing: -20,
);
