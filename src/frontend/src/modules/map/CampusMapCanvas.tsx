import React from 'react';
import { createRoot, type Root } from 'react-dom/client';
import mapboxgl, { type Map as MapboxMap } from 'mapbox-gl';
import 'mapbox-gl/dist/mapbox-gl.css';

import { SquareButton } from '../../components/ui/SquareButton';
import { LoadingSpinner } from '../../components/ui/LoadingSpinner';
import { MapMarker } from '../../components/ui/MapMarker';
import type { BuildingLocationDto } from '../../dtos/campus/BuildingLocationDto';
import type { StructureDto } from '../../dtos/campus/StructureDto';
import type { CampusDto } from '../../dtos/campus/CampusDto';
import type { MapMarkerItem } from '../../interfaces/MapMarkerItem';
import type { CampusModel3D } from '../../interfaces/CampusModel3D';
import { UCT_LOADING_PHRASES } from '../../constants/loadingPhrases';
import { useCampusModelsState } from '../../states/campusModelsState';
import { resolveModelUrl } from '../../utils/campusModelsRegistry';

import PlusIcon from '../../assets/svg/icons/icon_plus.svg?react';
import MinusIcon from '../../assets/svg/icons/icon_minus.svg?react';
import TargetIcon from '../../assets/svg/icons/icon_target.svg?react';
import {
  CAMPUS_CENTER,
  MAP_MAX_BOUNDS,
  MIN_ZOOM,
  MAX_ZOOM,
  INITIAL_ZOOM,
  INITIAL_PITCH,
  INITIAL_BEARING,
  resolveBuildingCoordinate,
  resolveStructureCoordinate,
  flyToCoordinate,
  setSharedMapInstanceRef,
} from './campusMapUtils';

export type { CampusCamera } from './campusMapUtils';

const MAPBOX_TOKEN = import.meta.env.VITE_MAPBOX_TOKEN;
const MAP_STYLE = 'mapbox://styles/mapbox/standard';

interface MarkerEntry {
  marker: mapboxgl.Marker;
  root: Root;
  lng: number;
  lat: number;
}

// Module-level persistent singleton so Mapbox only initializes once per session
let sharedContainerEl: HTMLDivElement | null = null;
let sharedMapInstance: MapboxMap | null = null;
let sharedMapLoaded = false;
let sharedMapError: string | null = null;
const sharedMarkers = new Map<string, MarkerEntry>();
const renderedModelMeta = new Map<string, { uri: string; lng: number; lat: number }>();
const loadListeners = new Set<() => void>();
const errorListeners = new Set<(err: string) => void>();
let lastDragEndTimestamp = 0;
let isDraggingMarker = false;
let activeCallbacks: {
  onMarkerClick?: (marker: MapMarkerItem) => void;
  onMarkerDrag?: (marker: MapMarkerItem, coords: [number, number]) => void;
  onMarkerDragEnd?: (marker: MapMarkerItem, coords: [number, number]) => void;
  markers?: MapMarkerItem[];
} = {};

function syncCampusModelsToMap(map: MapboxMap, models: CampusModel3D[]) {
  if (
    typeof map.addSource !== 'function' ||
    typeof map.getSource !== 'function' ||
    typeof map.getLayer !== 'function'
  ) {
    return;
  }

  try {
    const activeIds = new Set(models.map((m) => m.id));

    renderedModelMeta.forEach((_meta, id) => {
      if (!activeIds.has(id)) {
        const layerId = `campus-model-layer-${id}`;
        const sourceId = `campus-model-src-${id}`;
        if (map.getLayer(layerId)) map.removeLayer(layerId);
        if (map.getSource(sourceId)) map.removeSource(sourceId);
        renderedModelMeta.delete(id);
      }
    });

    models.forEach((item) => {
      const modelUrl = resolveModelUrl(item.file);
      if (!modelUrl) return;

      const sourceId = `campus-model-src-${item.id}`;
      const layerId = `campus-model-layer-${item.id}`;
      const [lng, lat] = item.coordinates;
      const prevMeta = renderedModelMeta.get(item.id);
      const needsSourceRebuild =
        !prevMeta ||
        !map.getSource(sourceId) ||
        prevMeta.uri !== modelUrl ||
        prevMeta.lng !== lng ||
        prevMeta.lat !== lat;

      const visibility = item.visible === false ? 'none' : 'visible';

      if (needsSourceRebuild) {
        if (map.getLayer(layerId)) map.removeLayer(layerId);
        if (map.getSource(sourceId)) map.removeSource(sourceId);

        // Untiled native 'model' source uses the actual 3D mesh bounds instead of a tiled GeoJSON point,
        // preventing large multi-building campus models from disappearing when zooming in close.
        map.addSource(sourceId, {
          type: 'model',
          models: {
            [item.id]: {
              uri: modelUrl,
              position: [lng, lat],
              orientation: [0, 0, 0],
            },
          },
        });

        map.addLayer({
          id: layerId,
          type: 'model',
          slot: 'middle',
          source: sourceId,
          layout: {
            visibility,
            'model-allow-density-reduction': false,
          },
          paint: {
            'model-opacity': 1,
            'model-rotation': item.rotation,
            'model-scale': item.scale,
            'model-translation': [0, 0, item.altitude],
            'model-cast-shadows': true,
            'model-receive-shadows': true,
            'model-ambient-occlusion-intensity': 0.6,
            'model-roughness': 0.85,
            'model-cutoff-fade-range': 0,
            'model-front-cutoff': [0, 0, 1],
          },
        });

        renderedModelMeta.set(item.id, { uri: modelUrl, lng, lat });
      } else if (map.getLayer(layerId)) {
        map.setLayoutProperty(layerId, 'visibility', visibility);
        map.setPaintProperty(layerId, 'model-rotation', item.rotation);
        map.setPaintProperty(layerId, 'model-scale', item.scale);
        map.setPaintProperty(layerId, 'model-translation', [0, 0, item.altitude]);
      }
    });
  } catch (error) {
    console.warn('Error syncing 3D campus models:', error);
  }
}

function ensureSharedMap(host: HTMLDivElement): {
  containerEl: HTMLDivElement;
  map: MapboxMap | null;
  isLoaded: boolean;
  error: string | null;
} {
  if (!sharedContainerEl) {
    sharedContainerEl = document.createElement('div');
    sharedContainerEl.className = 'relative h-full w-full';
  }

  // Attach containerEl to the live DOM host BEFORE constructing mapboxgl.Map
  // so clientWidth / clientHeight and computed styles are valid from frame 0.
  if (sharedContainerEl.parentElement !== host) {
    host.appendChild(sharedContainerEl);
  }

  if (!MAPBOX_TOKEN) {
    return {
      containerEl: sharedContainerEl,
      map: null,
      isLoaded: false,
      error: null,
    };
  }

  if (!sharedMapInstance && !sharedMapError) {
    try {
      mapboxgl.accessToken = MAPBOX_TOKEN;
      const map = new mapboxgl.Map({
        container: sharedContainerEl,
        style: MAP_STYLE,
        center: CAMPUS_CENTER,
        zoom: INITIAL_ZOOM,
        pitch: INITIAL_PITCH,
        bearing: INITIAL_BEARING,
        maxBounds: MAP_MAX_BOUNDS,
        minZoom: MIN_ZOOM,
        maxZoom: MAX_ZOOM,
        renderWorldCopies: false,
        fadeDuration: 100,
        attributionControl: false,
      });

      map.on('style.load', () => {
        try {
          map.setConfigProperty('basemap', 'show3dObjects', true);
          map.setConfigProperty('basemap', 'show3dTrees', true);
          map.setConfigProperty('basemap', 'show3dBuildings', false);
          map.setConfigProperty('basemap', 'show3dLandmarks', false);
          map.setConfigProperty('basemap', 'show3dFacades', false);
          map.setConfigProperty('basemap', 'showPointOfInterestLabels', false);
          map.setConfigProperty('basemap', 'showPlaceLabels', false);
          map.setConfigProperty('basemap', 'lightPreset', 'day');
          if (typeof map.setLights === 'function') {
            map.setLights([
              {
                id: 'uct-ambient',
                type: 'ambient',
                properties: {
                  color: 'rgba(255, 255, 255, 1)',
                  intensity: 0.58,
                },
              },
              {
                id: 'uct-sun',
                type: 'directional',
                properties: {
                  color: 'rgba(255, 252, 245, 1)',
                  intensity: 0.9,
                  direction: [215, 42],
                  'cast-shadows': true,
                  'shadow-intensity': 0.55,
                  'shadow-quality': 1,
                },
              },
            ]);
          }
        } catch (error) {
          console.warn('Mapbox config error:', error);
        }
      });

      map.addControl(new mapboxgl.AttributionControl({ compact: true }), 'bottom-right');
      map.on('load', () => {
        map.resize();
        sharedMapLoaded = true;
        loadListeners.forEach((listener) => listener());
      });
      map.on('error', (event) => console.error('Mapbox error:', event.error));

      sharedMapInstance = map;
      setSharedMapInstanceRef(map);
    } catch (error) {
      sharedMapError = error instanceof Error ? error.message : 'No se pudo inicializar Mapbox';
      errorListeners.forEach((listener) => listener(sharedMapError!));
    }
  } else if (sharedMapInstance) {
    sharedMapInstance.resize();
  }

  return {
    containerEl: sharedContainerEl,
    map: sharedMapInstance,
    isLoaded: sharedMapLoaded,
    error: sharedMapError,
  };
}

export interface CampusMapHandle {
  flyToMarker: (marker: MapMarkerItem | { coordinates: [number, number] }) => void;
  flyToBuilding: (building: BuildingLocationDto) => void;
  flyToStructure: (structure: StructureDto) => void;
  flyToCampus: (campus: CampusDto) => void;
  getMap: () => MapboxMap | null;
}

interface CampusMapCanvasProps {
  markers?: MapMarkerItem[];
  areMarkersLoading?: boolean;
  selectedMarkerId?: string | null;
  onMarkerClick?: (marker: MapMarkerItem) => void;
  onMapClick?: (coords: [number, number]) => void;
  markersDraggable?: boolean;
  onMarkerDrag?: (marker: MapMarkerItem, coords: [number, number]) => void;
  onMarkerDragEnd?: (marker: MapMarkerItem, coords: [number, number]) => void;
  cursorMode?: 'default' | 'crosshair' | 'grab' | 'pointer';
  showControls?: boolean;
  children?: React.ReactNode;
}

export const CampusMapCanvas = React.forwardRef<CampusMapHandle, CampusMapCanvasProps>(
  (
    {
      markers,
      areMarkersLoading = false,
      selectedMarkerId = null,
      onMarkerClick,
      onMapClick,
      markersDraggable = false,
      onMarkerDrag,
      onMarkerDragEnd,
      cursorMode = 'default',
      showControls = true,
      children,
    },
    ref
  ) => {
    const hostRef = React.useRef<HTMLDivElement | null>(null);
    const [isMapLoaded, setIsMapLoaded] = React.useState(sharedMapLoaded);
    const [mapError, setMapError] = React.useState<string | null>(sharedMapError);
    const campusModels = useCampusModelsState((state) => state.models);
    const [is3D, setIs3D] = React.useState(() =>
      sharedMapInstance ? sharedMapInstance.getPitch() > 1 : true
    );

    React.useImperativeHandle(
      ref,
      () => ({
        flyToMarker: (marker: MapMarkerItem | { coordinates: [number, number] }) => {
          if (!sharedMapInstance) return;
          flyToCoordinate(sharedMapInstance, marker.coordinates, {
            zoom: Math.max(sharedMapInstance.getZoom(), 17),
          });
        },
        flyToBuilding: (building: BuildingLocationDto) => {
          if (!sharedMapInstance) return;
          flyToCoordinate(sharedMapInstance, resolveBuildingCoordinate(building), {
            zoom: Math.max(sharedMapInstance.getZoom(), 17),
          });
        },
        flyToStructure: (structure: StructureDto) => {
          if (!sharedMapInstance) return;
          flyToCoordinate(sharedMapInstance, resolveStructureCoordinate(structure), {
            zoom: Math.max(sharedMapInstance.getZoom(), 17),
          });
        },
        flyToCampus: (campus: CampusDto) => {
          if (!sharedMapInstance) return;

          const executeFly = () => {
            if (!sharedMapInstance) return;
            const hasCoordinates =
              (campus.latitude !== 0 || campus.longitude !== 0) &&
              !Number.isNaN(campus.latitude) &&
              !Number.isNaN(campus.longitude);
            const coordinate: [number, number] = hasCoordinates
              ? [campus.longitude, campus.latitude]
              : CAMPUS_CENTER;
            const currently3D = sharedMapInstance.getPitch() > 1;
            const hasStoredCamera = campus.zoom > 0;

            flyToCoordinate(
              sharedMapInstance,
              coordinate,
              {
                zoom: hasStoredCamera ? campus.zoom : INITIAL_ZOOM,
                pitch: hasStoredCamera ? campus.pitch : currently3D ? INITIAL_PITCH : 0,
                bearing: hasStoredCamera ? campus.bearing : currently3D ? INITIAL_BEARING : 0,
              }
            );
          };

          if (!sharedMapLoaded) {
            sharedMapInstance.once('load', executeFly);
          } else {
            executeFly();
          }
        },
        getMap: () => sharedMapInstance,
      }),
      []
    );

    // Attach persistent Mapbox container to current view host
    React.useEffect(() => {
      const host = hostRef.current;
      if (!host) return;

      const { map, isLoaded, error } = ensureSharedMap(host);
      setIsMapLoaded(isLoaded);
      setMapError(error);

      const handleLoad = () => setIsMapLoaded(true);
      const handleError = (err: string) => setMapError(err);
      loadListeners.add(handleLoad);
      errorListeners.add(handleError);

      const handlePitchEnd = () => {
        if (!map) return;
        const next = map.getPitch() > 1;
        setIs3D((prev) => (prev === next ? prev : next));
      };

      if (map) {
        setIs3D(map.getPitch() > 1);
        map.on('pitchend', handlePitchEnd);
        map.resize();
      }

      return () => {
        loadListeners.delete(handleLoad);
        errorListeners.delete(handleError);
        if (map) {
          map.off('pitchend', handlePitchEnd);
        }
      };
    }, []);

    // Dynamic map canvas cursor
    React.useEffect(() => {
      const map = sharedMapInstance;
      if (!map) return;
      const canvas = map.getCanvas();
      if (!canvas) return;

      if (cursorMode === 'crosshair') {
        canvas.style.cursor = 'crosshair';
      } else if (cursorMode === 'grab') {
        canvas.style.cursor = 'grab';
      } else if (cursorMode === 'pointer') {
        canvas.style.cursor = 'pointer';
      } else {
        canvas.style.cursor = '';
      }
    }, [cursorMode, isMapLoaded]);

    // Ground click listener
    React.useEffect(() => {
      const map = sharedMapInstance;
      if (!map || !onMapClick) return;

      const handleClick = (event: mapboxgl.MapMouseEvent) => {
        // If a marker is currently being dragged or was just dropped within 350ms, ignore ground click
        if (isDraggingMarker || Date.now() - lastDragEndTimestamp < 350) {
          return;
        }
        onMapClick([event.lngLat.lng, event.lngLat.lat]);
      };

      map.on('click', handleClick);
      return () => {
        map.off('click', handleClick);
      };
    }, [onMapClick, isMapLoaded]);

    // Sync 3D campus models into Mapbox GL v3 native model layers
    React.useEffect(() => {
      const map = sharedMapInstance;
      if (!map || !isMapLoaded) return;
      syncCampusModelsToMap(map, campusModels);
    }, [campusModels, isMapLoaded]);

    activeCallbacks = {
      onMarkerClick,
      onMarkerDrag,
      onMarkerDragEnd,
      markers,
    };

    // Unified sync for any MapMarkerItem
    React.useEffect(() => {
      const map = sharedMapInstance;
      if (!map || !isMapLoaded) return;

      const activeMarkers = markers ?? [];
      const currentIds = new Set(activeMarkers.map((m) => m.id));

      sharedMarkers.forEach((entry, id) => {
        if (!currentIds.has(id)) {
          entry.marker.remove();
          entry.root.unmount();
          sharedMarkers.delete(id);
        }
      });

      activeMarkers.forEach((markerItem) => {
        const isActive = selectedMarkerId === markerItem.id;
        const [lng, lat] = markerItem.coordinates;
        const color = isActive ? 'green' : (markerItem.color ?? 'blue');
        const isModelHandle = markerItem.type === 'model';

        const content = (
          <MapMarker
            icon={markerItem.icon}
            color={color}
            isActive={isActive}
            badge={markerItem.badge}
            heatmapIntensity={markerItem.heatmapIntensity}
            shape={isModelHandle ? 'circle' : 'pin'}
            onClick={(e) => {
              e.stopPropagation();
              activeCallbacks.onMarkerClick?.(markerItem);
            }}
          />
        );

        let entry = sharedMarkers.get(markerItem.id);
        if (!entry) {
          const element = document.createElement('div');
          const root = createRoot(element);
          const marker = new mapboxgl.Marker({
            element,
            anchor: isModelHandle ? 'center' : 'bottom',
            draggable: !!markersDraggable,
          })
            .setLngLat([lng, lat])
            .addTo(map);

          marker.on('dragstart', () => {
            isDraggingMarker = true;
            lastDragEndTimestamp = Date.now();
            const current =
              activeCallbacks.markers?.find((m) => m.id === markerItem.id) || markerItem;
            activeCallbacks.onMarkerClick?.(current);
          });

          marker.on('drag', () => {
            isDraggingMarker = true;
            lastDragEndTimestamp = Date.now();
            const lngLat = marker.getLngLat();
            const currentEntry = sharedMarkers.get(markerItem.id);
            if (currentEntry) {
              currentEntry.lng = lngLat.lng;
              currentEntry.lat = lngLat.lat;
            }
            const current =
              activeCallbacks.markers?.find((m) => m.id === markerItem.id) || markerItem;
            activeCallbacks.onMarkerDrag?.(current, [lngLat.lng, lngLat.lat]);
          });

          marker.on('dragend', () => {
            isDraggingMarker = false;
            lastDragEndTimestamp = Date.now();
            const lngLat = marker.getLngLat();
            const currentEntry = sharedMarkers.get(markerItem.id);
            if (currentEntry) {
              currentEntry.lng = lngLat.lng;
              currentEntry.lat = lngLat.lat;
            }
            const current =
              activeCallbacks.markers?.find((m) => m.id === markerItem.id) || markerItem;
            activeCallbacks.onMarkerClick?.(current);
            activeCallbacks.onMarkerDragEnd?.(current, [lngLat.lng, lngLat.lat]);
          });

          entry = { marker, root, lng, lat };
          sharedMarkers.set(markerItem.id, entry);
        } else {
          entry.marker.setDraggable(!!markersDraggable);
          if (entry.lng !== lng || entry.lat !== lat) {
            entry.marker.setLngLat([lng, lat]);
            entry.lng = lng;
            entry.lat = lat;
          }
        }

        entry.root.render(content);
      });
    }, [markers, isMapLoaded, selectedMarkerId, markersDraggable]);

    const handleZoomIn = () => sharedMapInstance?.zoomIn({ duration: 300 });
    const handleZoomOut = () => sharedMapInstance?.zoomOut({ duration: 300 });

    const handleResetView = () => {
      const map = sharedMapInstance;
      if (!map) return;
      flyToCoordinate(map, CAMPUS_CENTER, {
        zoom: INITIAL_ZOOM,
        pitch: is3D ? INITIAL_PITCH : 0,
        bearing: is3D ? INITIAL_BEARING : 0,
      });
    };

    const handleToggleDimension = () => {
      const map = sharedMapInstance;
      if (!map) return;
      const next = !is3D;
      setIs3D(next);
      const { lng, lat } = map.getCenter();
      flyToCoordinate(map, [lng, lat], {
        zoom: map.getZoom(),
        pitch: next ? INITIAL_PITCH : 0,
        bearing: next ? INITIAL_BEARING : 0,
      });
    };

    const isDataLoading = !isMapLoaded || areMarkersLoading;

    return (
      <div className="w-full h-full absolute inset-0 overflow-hidden">
        <div ref={hostRef} className="h-full w-full" />

        {MAPBOX_TOKEN && !mapError && isDataLoading && (
          <div className="absolute inset-0 z-50 flex items-center justify-center bg-page-white/70 backdrop-blur-sm">
            <LoadingSpinner size="xl" texts={UCT_LOADING_PHRASES} />
          </div>
        )}

        {(!MAPBOX_TOKEN || mapError) && (
          <div className="absolute inset-0 z-30 flex items-center justify-center pointer-events-none p-4">
            <div className="bg-white/95 rounded-xl shadow-xl px-6 py-5 max-w-md text-center">
              <p className="text-page-dark font-semibold">
                {mapError ? 'No se pudo cargar el mapa' : 'Falta configurar Mapbox'}
              </p>
              <p className="text-sm text-gray-600 mt-1 break-words">
                {mapError ??
                  'Define VITE_MAPBOX_TOKEN en src/frontend/.env y reinicia el servidor o recompila la imagen.'}
              </p>
            </div>
          </div>
        )}

        {/* Map camera controls */}
        {showControls && (
          <div className="absolute bottom-6 right-6 z-20 flex items-end gap-6">
            <div className="flex flex-row items-center gap-2">
              <SquareButton
                onClick={handleToggleDimension}
                title={is3D ? 'Cambiar a vista 2D' : 'Cambiar a vista 3D'}
                className={is3D ? '!bg-page-blue !text-white' : ''}
              >
                <span className="text-base font-extrabold leading-none">{is3D ? '3D' : '2D'}</span>
              </SquareButton>

              <SquareButton onClick={handleResetView} title="Centrar mapa">
                <TargetIcon className="w-7 h-7" />
              </SquareButton>

              <div className="flex flex-row rounded-xl bg-page-white shadow-sm">
                <SquareButton
                  onClick={handleZoomIn}
                  title="Acercar mapa"
                  className="!rounded-r-none !shadow-none active:!scale-100"
                >
                  <PlusIcon className="w-8 h-8" />
                </SquareButton>
                <SquareButton
                  onClick={handleZoomOut}
                  title="Alejar mapa"
                  className="!rounded-l-none !shadow-none active:!scale-100"
                >
                  <MinusIcon className="w-8 h-8" />
                </SquareButton>
              </div>
            </div>
          </div>
        )}

        {children}
      </div>
    );
  }
);

CampusMapCanvas.displayName = 'CampusMapCanvas';
