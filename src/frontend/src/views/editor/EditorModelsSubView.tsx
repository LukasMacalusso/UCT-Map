import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { Panel } from '../../components/layout/Panel';
import { Button } from '../../components/ui/Button';
import { SquareButton } from '../../components/ui/SquareButton';
import { Input } from '../../components/ui/Input';
import { Select } from '../../components/ui/Select';
import { ModalOverlay } from '../../components/layout/ModalOverlay';
import { CloseButton } from '../../components/ui/ExitButton';
import { CampusMapCanvas, type CampusMapHandle } from '../../modules/map/CampusMapCanvas';
import {
  CAMPUS_CENTER,
  getSharedMapCamera,
} from '../../modules/map/campusMapUtils';
import { useCampuses } from '../../hooks/useCampus';
import { useCampusModelsState } from '../../states/campusModelsState';
import { useUiState } from '../../states/uiState';
import {
  AVAILABLE_MODEL_FILES,
  DEFAULT_CAMPUS_MODELS,
  formatCampusModelsJson,
} from '../../utils/campusModelsRegistry';
import type { CampusModel3D } from '../../interfaces/CampusModel3D';
import type { MapMarkerItem } from '../../interfaces/MapMarkerItem';
import { textPageColors } from '../../constants/colors';

import CubeModelIcon from '../../assets/svg/icons/icon_cube.svg?react';
import EditPointIcon from '../../assets/svg/icons/icon_edit_point.svg?react';
import DocumentIcon from '../../assets/svg/icons/icon_document.svg?react';
import BuildingIcon from '../../assets/svg/icons/icon_building.svg?react';
import PencilIcon from '../../assets/svg/icons/icon_pencil.svg?react';
import TrashIcon from '../../assets/svg/icons/icon_trash.svg?react';
import PlusIcon from '../../assets/svg/icons/icon_plus.svg?react';
import TargetIcon from '../../assets/svg/icons/icon_target.svg?react';

type ModelsPanelMode = 'list' | 'edit';

const buildDefaultModelName = (file: string, index: number): string => {
  const cleanBase = file.replace(/\.(glb|gltf)$/i, '').replace(/[_-]+/g, ' ').trim();
  if (!cleanBase) return `Modelo ${index + 1}`;
  return cleanBase.charAt(0).toUpperCase() + cleanBase.slice(1);
};

export const EditorModelsSubView = () => {
  const [mode, setMode] = useState<ModelsPanelMode>('list');
  const [selectedModelId, setSelectedModelId] = useState<string | null>(null);
  const [selectedCampusId, setSelectedCampusId] = useState('');
  const [isExportOpen, setIsExportOpen] = useState(false);
  const [unlockAxisScale, setUnlockAxisScale] = useState(false);

  const mapRef = useRef<CampusMapHandle | null>(null);
  const lastFlownCampusIdRef = useRef<string | null>(null);

  const { data: campuses } = useCampuses();
  const models = useCampusModelsState((state) => state.models);
  const addModel = useCampusModelsState((state) => state.addModel);
  const updateModel = useCampusModelsState((state) => state.updateModel);
  const removeModel = useCampusModelsState((state) => state.removeModel);
  const resetToSaved = useCampusModelsState((state) => state.resetToSaved);

  const notifyEditor = useUiState((state) => state.notifyEditor);
  const showAlert = useUiState((state) => state.showAlert);

  const activeCampusId = selectedCampusId || campuses?.[0]?.id || '';

  useEffect(() => {
    if (!activeCampusId || !campuses || campuses.length === 0) return;
    if (lastFlownCampusIdRef.current === activeCampusId) return;

    const campus = campuses.find((c) => c.id === activeCampusId);
    if (!campus) return;

    lastFlownCampusIdRef.current = activeCampusId;
    mapRef.current?.flyToCampus(campus);
  }, [activeCampusId, campuses]);

  const selectedModel = useMemo(
    () => models.find((m) => m.id === selectedModelId) ?? null,
    [models, selectedModelId],
  );

  const modelMarkers = useMemo<MapMarkerItem[]>(
    () =>
      models.map((item) => ({
        id: item.id,
        name: item.name,
        type: 'model',
        coordinates: item.coordinates,
        color: item.id === selectedModelId ? 'green' : 'blue',
        icon: <EditPointIcon className="w-5 h-5" />,
        data: item,
      })),
    [models, selectedModelId],
  );

  const exportedJson = useMemo(() => formatCampusModelsJson(models), [models]);
  const savedJson = useMemo(() => formatCampusModelsJson(DEFAULT_CAMPUS_MODELS), []);
  const hasUnsavedChanges = exportedJson !== savedJson;

  const modelFileOptions = useMemo(
    () =>
      AVAILABLE_MODEL_FILES.map((file) => ({
        value: file,
        label: file,
      })),
    [],
  );

  const handleCampusChange = (campusId: string) => {
    setSelectedCampusId(campusId);
    const campus = campuses?.find((c) => c.id === campusId);
    if (campus) {
      lastFlownCampusIdRef.current = campusId;
      mapRef.current?.flyToCampus(campus);
    }
  };

  const handleSelectModel = (model: CampusModel3D) => {
    setSelectedModelId(model.id);
    mapRef.current?.flyToMarker({ coordinates: model.coordinates });
  };

  const handleStartEdit = (model: CampusModel3D) => {
    setSelectedModelId(model.id);
    const [sx, sy, sz] = model.scale;
    setUnlockAxisScale(!(sx === sy && sy === sz));
    setMode('edit');
    mapRef.current?.flyToMarker({ coordinates: model.coordinates });
  };

  const handleAddModel = () => {
    const defaultFile = AVAILABLE_MODEL_FILES[0];
    if (!defaultFile) {
      notifyEditor('No se encontraron archivos .glb/.gltf en src/assets/models/.', 'error');
      return;
    }

    const cam = getSharedMapCamera();
    const coords: [number, number] = cam
      ? [Number(cam.longitude.toFixed(7)), Number(cam.latitude.toFixed(7))]
      : [...CAMPUS_CENTER];

    const newModel: CampusModel3D = {
      id: `model-${Date.now().toString(36)}`,
      name: buildDefaultModelName(defaultFile, models.length),
      file: defaultFile,
      coordinates: coords,
      altitude: 0,
      rotation: [0, 0, 0],
      scale: [1, 1, 1],
      visible: true,
    };

    addModel(newModel);
    setSelectedModelId(newModel.id);
    setUnlockAxisScale(false);
    setMode('edit');
    notifyEditor(`Modelo "${newModel.name}" añadido al mapa.`);
  };

  const handleRequestDeleteModel = (model: CampusModel3D) => {
    showAlert({
      title: 'Eliminar modelo 3D',
      description: `¿Deseas quitar el modelo "${model.name}" del mapa? Recuerda copiar el JSON actualizado si quieres guardar este cambio.`,
      initialDurationMs: 1200,
      options: [
        {
          label: 'Cancelar',
          color: 'gray',
          onClick: () => {},
        },
        {
          label: 'Sí, quitar',
          color: 'red',
          onClick: () => {
            removeModel(model.id);
            if (selectedModelId === model.id) {
              setSelectedModelId(null);
              setMode('list');
            }
            notifyEditor(`Modelo "${model.name}" eliminado.`);
          },
        },
      ],
    });
  };

  const handleMarkerClick = useCallback((marker: MapMarkerItem) => {
    setSelectedModelId(marker.id);
    setMode('edit');
  }, []);

  const handleMarkerDrag = useCallback(
    (marker: MapMarkerItem, coords: [number, number]) => {
      updateModel(marker.id, {
        coordinates: [Number(coords[0].toFixed(7)), Number(coords[1].toFixed(7))],
      });
    },
    [updateModel],
  );

  const handleMarkerDragEnd = useCallback(
    (marker: MapMarkerItem, coords: [number, number]) => {
      updateModel(marker.id, {
        coordinates: [Number(coords[0].toFixed(7)), Number(coords[1].toFixed(7))],
      });
      notifyEditor(`Posición de "${marker.name}" actualizada.`);
    },
    [updateModel, notifyEditor],
  );

  const handleMoveToCameraCenter = () => {
    if (!selectedModel) return;
    const cam = getSharedMapCamera();
    if (!cam) return;
    updateModel(selectedModel.id, {
      coordinates: [Number(cam.longitude.toFixed(7)), Number(cam.latitude.toFixed(7))],
    });
    notifyEditor(`Modelo "${selectedModel.name}" movido al centro de la cámara.`);
  };

  const handleCopyJson = async () => {
    try {
      await navigator.clipboard.writeText(exportedJson);
      notifyEditor('JSON copiado al portapapeles. Pégalo en src/frontend/src/data/campusModels.json');
    } catch {
      setIsExportOpen(true);
      notifyEditor('No se pudo copiar automáticamente; copia el texto desde el modal.', 'info');
    }
  };

  const handleDownloadJson = () => {
    const blob = new Blob([`${exportedJson}\n`], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = 'campusModels.json';
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
    URL.revokeObjectURL(url);
    notifyEditor('Archivo campusModels.json descargado.');
  };

  const handleReset = () => {
    resetToSaved();
    setSelectedModelId(null);
    setMode('list');
    notifyEditor('Modelos restablecidos a campusModels.json.', 'info');
  };

  return (
    <div className="w-full h-full relative overflow-hidden">
      <CampusMapCanvas
        ref={mapRef}
        markers={modelMarkers}
        selectedMarkerId={selectedModelId}
        onMarkerClick={handleMarkerClick}
        markersDraggable={true}
        onMarkerDrag={handleMarkerDrag}
        onMarkerDragEnd={handleMarkerDragEnd}
        cursorMode="default"
        showControls={true}
      >
        {/* Right Side: Campus Selector (immediately to the left of panel) + Models Editor Panel */}
        <div className="absolute top-6 right-4 sm:right-6 bottom-24 z-40 flex flex-row items-start justify-end gap-4 pointer-events-none max-w-[calc(100%-2rem)]">
          <div className="hidden md:block w-64 lg:w-72 shrink-0 pointer-events-auto">
            <Select
              label="Ir a Campus"
              labelColor={textPageColors.dark}
              options={(campuses ?? []).map((campus) => ({
                value: campus.id,
                label: campus.name,
              }))}
              value={activeCampusId}
              onChange={handleCampusChange}
              icon={<BuildingIcon className="w-5 h-5 text-gray-700" />}
            />
          </div>

          <div className="flex h-full w-[calc(100vw-2rem)] sm:w-[24rem] lg:w-[28.25rem] max-w-[28.25rem] flex-col pointer-events-auto">
            <Panel
              withUctBorder={false}
              size="lg"
              outerClassName="shadow-2xl !w-full !h-full min-h-0"
              innerClassName="p-6 flex flex-col gap-4 h-full min-h-0"
            >
            {/* ==================================================== */}
            {/* MODE: LIST                                           */}
            {/* ==================================================== */}
            {mode === 'list' && (
              <>
                <div className="flex items-start justify-between gap-2 pb-2 border-b border-gray-100 shrink-0">
                  <div className="flex items-center gap-3 min-w-0">
                    <div className="w-10 h-10 rounded-xl bg-page-blue text-white flex items-center justify-center shrink-0 shadow-xs">
                      <CubeModelIcon className="w-5 h-5" />
                    </div>
                    <div className="flex flex-col min-w-0">
                      <h2 className="text-xl font-bold text-gray-800 uppercase tracking-tight">
                        Modelos 3D
                      </h2>
                      <span className="text-xs text-gray-500 font-medium">
                        {models.length} {models.length === 1 ? 'modelo en escena' : 'modelos en escena'} •{' '}
                        {AVAILABLE_MODEL_FILES.length}{' '}
                        {AVAILABLE_MODEL_FILES.length === 1 ? 'archivo disponible' : 'archivos disponibles'}
                      </span>
                    </div>
                  </div>
                </div>

                <div className="flex flex-1 min-h-0 flex-col gap-2.5 overflow-y-auto pr-1">
                  {AVAILABLE_MODEL_FILES.length === 0 && (
                    <div className="rounded-xl border border-amber-200 bg-amber-50 p-4 text-xs font-medium text-amber-900">
                      No se detectaron archivos <code>.glb</code> o <code>.gltf</code> en{' '}
                      <code>src/frontend/src/assets/models/</code>.
                    </div>
                  )}

                  {models.length === 0 && AVAILABLE_MODEL_FILES.length > 0 && (
                    <div className="flex flex-col items-center justify-center py-10 px-4 text-center border-2 border-dashed border-gray-200 rounded-xl gap-2">
                      <CubeModelIcon className="w-10 h-10 text-gray-300" />
                      <span className="text-sm font-bold text-gray-600">
                        Sin modelos posicionados aún
                      </span>
                      <span className="text-xs text-gray-400">
                        Haz clic en &quot;Añadir modelo&quot; para colocar un archivo y ajustar su
                        ubicación en el mapa.
                      </span>
                    </div>
                  )}

                  {models.map((model) => {
                    const isSelected = selectedModelId === model.id;
                    return (
                      <div
                        key={model.id}
                        onClick={() => handleSelectModel(model)}
                        className={`flex items-center justify-between gap-3 rounded-xl border p-3.5 transition-all cursor-pointer ${
                          isSelected
                            ? 'border-page-blue bg-blue-50/60 shadow-sm'
                            : 'border-gray-200 bg-white hover:border-gray-300 hover:bg-gray-50/60'
                        }`}
                      >
                        <div className="flex flex-col min-w-0 flex-1">
                          <div className="flex items-center gap-2 min-w-0">
                            <span className="truncate text-base font-bold text-gray-800">
                              {model.name}
                            </span>
                            {model.visible === false && (
                              <span className="text-[10px] font-bold uppercase px-1.5 py-0.5 rounded bg-gray-200 text-gray-600 shrink-0">
                                Oculto
                              </span>
                            )}
                          </div>
                          <span className="truncate text-xs font-semibold text-page-blue mt-0.5">
                            {model.file}
                          </span>
                          <span className="text-[11px] font-medium text-gray-400 mt-0.5 tabular-nums">
                            {model.coordinates[1].toFixed(5)}, {model.coordinates[0].toFixed(5)} • Rot{' '}
                            {Math.round(model.rotation[2])}° • Esc {model.scale[0]}x
                          </span>
                        </div>

                        <div className="flex items-center gap-1.5 shrink-0">
                          <SquareButton
                            type="button"
                            title="Editar modelo"
                            className="!w-10 !h-10 !rounded-xl shrink-0 !shadow-none border border-gray-200 hover:border-page-blue hover:bg-blue-50/70 transition-colors [&>span]:!w-5 [&>span]:!h-5"
                            onClick={(e) => {
                              e.stopPropagation();
                              handleStartEdit(model);
                            }}
                          >
                            <PencilIcon className="w-5 h-5 pointer-events-none text-page-blue" />
                          </SquareButton>

                          <SquareButton
                            type="button"
                            title="Eliminar modelo"
                            className="!w-10 !h-10 !rounded-xl shrink-0 !shadow-none border border-gray-200 hover:border-page-red hover:bg-red-50/70 active:!bg-page-red transition-colors [&>span]:!w-5 [&>span]:!h-5"
                            onClick={(e) => {
                              e.stopPropagation();
                              handleRequestDeleteModel(model);
                            }}
                          >
                            <TrashIcon className="w-5 h-5 pointer-events-none text-page-red" />
                          </SquareButton>
                        </div>
                      </div>
                    );
                  })}
                </div>

                {/* Footer Actions */}
                <div className="flex flex-col gap-2 pt-2 border-t border-gray-100 shrink-0">
                  <Button
                    type="button"
                    color="blue"
                    variant="solid"
                    size="md"
                    className="!w-full flex items-center justify-center gap-2 font-bold"
                    onClick={handleAddModel}
                    disabled={AVAILABLE_MODEL_FILES.length === 0}
                  >
                    <PlusIcon className="w-5 h-5" />
                    Añadir modelo 3D
                  </Button>

                  <Button
                    type="button"
                    color="dark"
                    variant="solid"
                    size="md"
                    className="!w-full flex items-center justify-center gap-2 font-bold"
                    onClick={() => setIsExportOpen(true)}
                  >
                    <DocumentIcon className="w-5 h-5" />
                    Ver / Exportar
                  </Button>

                  {hasUnsavedChanges && (
                    <button
                      type="button"
                      onClick={handleReset}
                      className="text-xs font-bold text-gray-500 hover:text-page-red transition-colors cursor-pointer self-center pt-0.5"
                    >
                      Restablecer a campusModels.json
                    </button>
                  )}
                </div>
              </>
            )}

            {/* ==================================================== */}
            {/* MODE: EDIT SELECTED MODEL                            */}
            {/* ==================================================== */}
            {mode === 'edit' && selectedModel && (
              <>
                <div className="flex items-center justify-between gap-2 pb-2 border-b border-gray-100 shrink-0">
                  <div className="flex flex-col min-w-0">
                    <h2 className="text-lg font-bold text-gray-800 uppercase tracking-tight truncate">
                      Editar Modelo 3D
                    </h2>
                    <span className="text-xs font-medium text-gray-500 truncate">
                      {selectedModel.file}
                    </span>
                  </div>
                  <button
                    type="button"
                    onClick={() => setMode('list')}
                    className="text-xs font-bold text-page-blue hover:underline cursor-pointer shrink-0"
                  >
                    ← Lista
                  </button>
                </div>

                <div className="flex flex-1 min-h-0 flex-col gap-3.5 overflow-y-auto pr-1">
                  {/* Name */}
                  <Input
                    label="Nombre"
                    labelColor="text-gray-700"
                    placeholder="Ej: Campus San Francisco"
                    value={selectedModel.name}
                    onChange={(e) => updateModel(selectedModel.id, { name: e.target.value })}
                  />

                  {/* File Selector */}
                  <Select
                    label="Archivo"
                    labelColor="text-gray-700"
                    options={modelFileOptions}
                    value={selectedModel.file}
                    onChange={(file) => updateModel(selectedModel.id, { file })}
                    icon={<CubeModelIcon className="w-5 h-5 text-gray-700" />}
                  />

                  {/* Coordinates */}
                  <div className="flex flex-col gap-2 rounded-xl bg-gray-50 p-3 border border-gray-200">
                    <div className="flex items-center justify-between">
                      <span className="text-xs font-bold text-gray-600 uppercase">
                        Posición (Coordenadas)
                      </span>
                      <button
                        type="button"
                        onClick={handleMoveToCameraCenter}
                        className="inline-flex items-center gap-1 text-xs font-bold text-page-blue hover:underline cursor-pointer"
                      >
                        <TargetIcon className="w-3.5 h-3.5" />
                        Traer al centro
                      </button>
                    </div>

                    <div className="grid grid-cols-2 gap-2">
                      <div className="flex flex-col gap-1">
                        <label className="text-[11px] font-bold text-gray-500">Latitud</label>
                        <input
                          type="number"
                          step="0.00001"
                          value={selectedModel.coordinates[1]}
                          onChange={(e) => {
                            const lat = Number(e.target.value);
                            if (Number.isFinite(lat)) {
                              updateModel(selectedModel.id, {
                                coordinates: [selectedModel.coordinates[0], lat],
                              });
                            }
                          }}
                          className="w-full rounded-xl border border-gray-300 bg-white px-2.5 py-1.5 text-xs font-semibold text-gray-800 tabular-nums focus:outline-none focus:border-page-blue"
                        />
                      </div>

                      <div className="flex flex-col gap-1">
                        <label className="text-[11px] font-bold text-gray-500">Longitud</label>
                        <input
                          type="number"
                          step="0.00001"
                          value={selectedModel.coordinates[0]}
                          onChange={(e) => {
                            const lng = Number(e.target.value);
                            if (Number.isFinite(lng)) {
                              updateModel(selectedModel.id, {
                                coordinates: [lng, selectedModel.coordinates[1]],
                              });
                            }
                          }}
                          className="w-full rounded-xl border border-gray-300 bg-white px-2.5 py-1.5 text-xs font-semibold text-gray-800 tabular-nums focus:outline-none focus:border-page-blue"
                        />
                      </div>
                    </div>
                  </div>

                  {/* Rotation */}
                  <div className="flex flex-col gap-2 rounded-xl bg-gray-50 p-3 border border-gray-200">
                    <div className="flex items-center justify-between">
                      <span className="text-xs font-bold text-gray-600 uppercase">
                        Rotación (Grados)
                      </span>
                      <span className="text-xs font-bold text-page-blue tabular-nums">
                        Z: {Math.round(selectedModel.rotation[2])}°
                      </span>
                    </div>

                    <input
                      type="range"
                      min={0}
                      max={360}
                      step={1}
                      value={((selectedModel.rotation[2] % 360) + 360) % 360}
                      onChange={(e) => {
                        const z = Number(e.target.value);
                        updateModel(selectedModel.id, {
                          rotation: [selectedModel.rotation[0], selectedModel.rotation[1], z],
                        });
                      }}
                      className="w-full accent-page-blue cursor-pointer"
                    />

                    <div className="grid grid-cols-3 gap-2">
                      {(['X', 'Y', 'Z'] as const).map((axis, idx) => (
                        <div key={axis} className="flex flex-col gap-1">
                          <label className="text-[11px] font-bold text-gray-500">Eje {axis}</label>
                          <input
                            type="number"
                            step="1"
                            value={selectedModel.rotation[idx]}
                            onChange={(e) => {
                              const val = Number(e.target.value);
                              if (!Number.isFinite(val)) return;
                              const next: [number, number, number] = [...selectedModel.rotation];
                              next[idx] = val;
                              updateModel(selectedModel.id, { rotation: next });
                            }}
                            className="w-full rounded-xl border border-gray-300 bg-white px-2 py-1 text-xs font-semibold text-gray-800 tabular-nums focus:outline-none focus:border-page-blue"
                          />
                        </div>
                      ))}
                    </div>
                  </div>

                  {/* Scale */}
                  <div className="flex flex-col gap-2 rounded-xl bg-gray-50 p-3 border border-gray-200">
                    <div className="flex items-center justify-between">
                      <span className="text-xs font-bold text-gray-600 uppercase">Escala</span>
                      <label className="inline-flex items-center gap-1.5 text-[11px] font-semibold text-gray-600 cursor-pointer">
                        <input
                          type="checkbox"
                          checked={unlockAxisScale}
                          onChange={(e) => setUnlockAxisScale(e.target.checked)}
                          className="accent-page-blue"
                        />
                        Por eje (X/Y/Z)
                      </label>
                    </div>

                    {!unlockAxisScale ? (
                      <div className="flex items-center gap-2">
                        <input
                          type="range"
                          min={0.05}
                          max={5}
                          step={0.05}
                          value={Math.min(5, Math.max(0.05, selectedModel.scale[0]))}
                          onChange={(e) => {
                            const s = Number(e.target.value);
                            updateModel(selectedModel.id, { scale: [s, s, s] });
                          }}
                          className="flex-1 accent-page-blue cursor-pointer"
                        />
                        <input
                          type="number"
                          step="0.05"
                          min="0.01"
                          value={selectedModel.scale[0]}
                          onChange={(e) => {
                            const s = Number(e.target.value);
                            if (Number.isFinite(s) && s > 0) {
                              updateModel(selectedModel.id, { scale: [s, s, s] });
                            }
                          }}
                          className="w-20 rounded-xl border border-gray-300 bg-white px-2 py-1 text-xs font-semibold text-gray-800 tabular-nums focus:outline-none focus:border-page-blue"
                        />
                      </div>
                    ) : (
                      <div className="grid grid-cols-3 gap-2">
                        {(['X', 'Y', 'Z'] as const).map((axis, idx) => (
                          <div key={axis} className="flex flex-col gap-1">
                            <label className="text-[11px] font-bold text-gray-500">Esc {axis}</label>
                            <input
                              type="number"
                              step="0.05"
                              min="0.01"
                              value={selectedModel.scale[idx]}
                              onChange={(e) => {
                                const val = Number(e.target.value);
                                if (!Number.isFinite(val) || val <= 0) return;
                                const next: [number, number, number] = [...selectedModel.scale];
                                next[idx] = val;
                                updateModel(selectedModel.id, { scale: next });
                              }}
                              className="w-full rounded-xl border border-gray-300 bg-white px-2 py-1 text-xs font-semibold text-gray-800 tabular-nums focus:outline-none focus:border-page-blue"
                            />
                          </div>
                        ))}
                      </div>
                    )}
                  </div>

                  {/* Altitude & Visibility */}
                  <div className="flex flex-col gap-2 rounded-xl bg-gray-50 p-3 border border-gray-200">
                    <div className="flex items-center justify-between">
                      <span className="text-xs font-bold text-gray-600 uppercase">
                        Elevación / Altitud (m)
                      </span>
                      <span className="text-xs font-bold text-page-blue tabular-nums">
                        {selectedModel.altitude} m
                      </span>
                    </div>

                    <div className="flex items-center gap-2">
                      <input
                        type="range"
                        min={-20}
                        max={50}
                        step={0.5}
                        value={Math.min(50, Math.max(-20, selectedModel.altitude))}
                        onChange={(e) =>
                          updateModel(selectedModel.id, { altitude: Number(e.target.value) })
                        }
                        className="flex-1 accent-page-blue cursor-pointer"
                      />
                      <input
                        type="number"
                        step="0.5"
                        value={selectedModel.altitude}
                        onChange={(e) => {
                          const alt = Number(e.target.value);
                          if (Number.isFinite(alt)) {
                            updateModel(selectedModel.id, { altitude: alt });
                          }
                        }}
                        className="w-20 rounded-xl border border-gray-300 bg-white px-2 py-1 text-xs font-semibold text-gray-800 tabular-nums focus:outline-none focus:border-page-blue"
                      />
                    </div>

                    <label className="inline-flex items-center gap-2 pt-1 text-xs font-semibold text-gray-700 cursor-pointer">
                      <input
                        type="checkbox"
                        checked={selectedModel.visible !== false}
                        onChange={(e) =>
                          updateModel(selectedModel.id, { visible: e.target.checked })
                        }
                        className="accent-page-blue"
                      />
                      Visible en el mapa
                    </label>
                  </div>
                </div>

                <div className="flex items-center gap-2 pt-2 border-t border-gray-100 shrink-0">
                  <Button
                    type="button"
                    color="dark"
                    variant="solid"
                    size="md"
                    className="flex-1 !w-auto flex items-center justify-center gap-2 font-bold text-xs"
                    onClick={() => setIsExportOpen(true)}
                  >
                    <DocumentIcon className="w-4 h-4" />
                    Ver / Exportar
                  </Button>
                  <Button
                    type="button"
                    color="blue"
                    variant="solid"
                    size="md"
                    className="flex-1 !w-auto font-bold text-xs"
                    onClick={() => setMode('list')}
                  >
                    Listo
                  </Button>
                </div>
              </>
            )}
          </Panel>
          </div>
        </div>
      </CampusMapCanvas>

      {/* Export JSON Modal */}
      <ModalOverlay isOpen={isExportOpen} onClose={() => setIsExportOpen(false)}>
        <Panel
          withUctBorder={true}
          color="white"
          size="md"
          outerClassName="w-[min(40rem,calc(100vw-2rem))] shadow-2xl"
          innerClassName="p-6 flex flex-col gap-4 max-h-[85vh]"
        >
          <div className="flex items-start justify-between gap-2 pb-2 border-b border-gray-100">
            <div className="flex flex-col">
              <h3 className="text-lg font-bold text-gray-800 uppercase tracking-tight">
                Exportar configuración de modelos 3D
              </h3>
              <span className="text-xs font-medium text-gray-500">
                Copia o descarga este archivo y guárdalo en{' '}
                <code>src/frontend/src/data/campusModels.json</code>
              </span>
            </div>
            <CloseButton variant="ghost" size="md" onClick={() => setIsExportOpen(false)} />
          </div>

          <pre className="flex-1 min-h-[12rem] max-h-[50vh] overflow-auto rounded-xl bg-gray-900 text-emerald-300 p-4 text-xs font-mono leading-relaxed select-all">
            {exportedJson}
          </pre>

          <div className="flex items-center justify-end gap-2 pt-2 border-t border-gray-100">
            <Button
              type="button"
              color="dark"
              variant="solid"
              size="md"
              className="!w-auto px-4 flex items-center justify-center gap-2 font-bold text-xs"
              onClick={handleDownloadJson}
            >
              <DocumentIcon className="w-4 h-4" />
              Descargar .json
            </Button>
            <Button
              type="button"
              color="blue"
              variant="solid"
              size="md"
              className="!w-auto px-5 font-bold text-xs"
              onClick={handleCopyJson}
            >
              Copiar JSON
            </Button>
          </div>
        </Panel>
      </ModalOverlay>
    </div>
  );
};
