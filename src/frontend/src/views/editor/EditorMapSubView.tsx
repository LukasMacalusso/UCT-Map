import { useState, useCallback, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { MapEditorPanel, type EditorMapTool } from '../../modules/admin/MapEditorPanel';
import { EditorMapCanvas } from './EditorMapCanvas';
import { Button } from '../../components/ui/Button';
import { Input } from '../../components/ui/Input';
import { FileUpload } from '../../components/ui/FileUpload';
import { ModalOverlay } from '../../components/layout/ModalOverlay';
import {
  compressImagesToWebpDataUrls,
  serializeBuildingPhotos,
} from '../../utils/imageCompressor';
import { useUiState } from '../../states/uiState';
import {
  useCampuses,
  useCreateBuilding,
  useUpdateBuildingLocation,
  useDeleteBuilding,
  useCreateStructure,
  useUpdateStructureLocation,
  useDeleteStructure,
  useCategories,
} from '../../hooks/useCampus';
import type { MapMarkerItem } from '../../interfaces/MapMarkerItem';

import BuildingIcon from '../../assets/svg/icons/icon_building.svg?react';
import CubeIcon from '../../assets/svg/icons/icon_category_cube.svg?react';

export const EditorMapSubView = () => {
  const navigate = useNavigate();
  const notifyEditor = useUiState((state) => state.notifyEditor);
  const showAlert = useUiState((state) => state.showAlert);
  const closeAlert = useUiState((state) => state.closeAlert);

  // Active Tool & Selected Marker
  const [activeTool, setActiveTool] = useState<EditorMapTool>('none');
  const [selectedMarker, setSelectedMarker] = useState<MapMarkerItem | null>(null);
  const [activeCampusId, setActiveCampusId] = useState('');

  // Creation modal state
  const [isCreateOpen, setIsCreateOpen] = useState(false);
  const [pendingCoords, setPendingCoords] = useState<[number, number] | null>(null);
  const [newEntityType, setNewEntityType] = useState<'building' | 'structure'>('building');
  const [newEntityName, setNewEntityName] = useState('');
  const [newFloorsCount, setNewFloorsCount] = useState(1);
  const [newCategoryId, setNewCategoryId] = useState('');
  const [createCampusId, setCreateCampusId] = useState('');
  const [newBuildingFiles, setNewBuildingFiles] = useState<File[]>([]);
  const [isCompressingPhotos, setIsCompressingPhotos] = useState(false);

  // Queries & Mutations
  const { data: campuses } = useCampuses();
  const { data: categories } = useCategories();

  const createBuilding = useCreateBuilding();
  const updateBuildingLocation = useUpdateBuildingLocation();
  const deleteBuilding = useDeleteBuilding();
  const createStructure = useCreateStructure();
  const updateStructureLocation = useUpdateStructureLocation();
  const deleteStructure = useDeleteStructure();

  const effectiveCampusId = activeCampusId || campuses?.[0]?.id || '';

  // Confirm delete
  const handleConfirmDelete = useCallback(
    (targetMarker: MapMarkerItem) => {
      if (targetMarker.type === 'building') {
        deleteBuilding.mutate(targetMarker.id, {
          onSuccess: () => {
            notifyEditor(`Edificio "${targetMarker.name}" eliminado.`);
            setSelectedMarker((prev) => (prev?.id === targetMarker.id ? null : prev));
            setActiveTool('none');
          },
        });
      } else {
        deleteStructure.mutate(targetMarker.id, {
          onSuccess: () => {
            notifyEditor(`Estructura "${targetMarker.name}" eliminada.`);
            setSelectedMarker((prev) => (prev?.id === targetMarker.id ? null : prev));
            setActiveTool('none');
          },
        });
      }
    },
    [deleteBuilding, deleteStructure, notifyEditor],
  );

  const openDeleteMarkerAlert = useCallback(
    (marker: MapMarkerItem) => {
      showAlert({
        title: marker.type === 'building' ? 'Eliminar edificio' : 'Eliminar estructura',
        description: `¿Estás seguro de que deseas eliminar ${
          marker.type === 'building' ? 'el edificio' : 'la estructura'
        } "${marker.name}"? Esta acción no se puede deshacer.`,
        initialDurationMs: 1500,
        options: [
          {
            label: 'Cancelar',
            color: 'gray',
            onClick: () => {},
          },
          {
            label: 'Sí, eliminar',
            color: 'red',
            onClick: () => handleConfirmDelete(marker),
          },
        ],
      });
    },
    [showAlert, handleConfirmDelete],
  );

  // Cancel tool or selection on Escape key
  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        setActiveTool('none');
        setIsCreateOpen(false);
        closeAlert();
        setSelectedMarker(null);
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [closeAlert]);

  // Map Ground Click (triggered in 'create' mode or deselects)
  const handleMapClick = useCallback(
    (coords: [number, number]) => {
      if (activeTool === 'create') {
        const [lng, lat] = coords;
        setPendingCoords([lng, lat]);
        setNewEntityName('');
        setNewEntityType('building');
        setNewFloorsCount(1);
        setNewCategoryId(categories?.[0]?.id || '');
        setCreateCampusId(effectiveCampusId);
        setNewBuildingFiles([]);
        setIsCreateOpen(true);
      } else {
        setSelectedMarker(null);
      }
    },
    [activeTool, categories, effectiveCampusId],
  );

  const handleCampusChange = useCallback((campusId: string) => {
    setActiveCampusId(campusId);
    setSelectedMarker(null);
    setActiveTool('none');
  }, []);

  // Marker Click
  const handleMarkerClick = useCallback(
    (marker: MapMarkerItem) => {
      setSelectedMarker(marker);

      if (activeTool === 'inspect') {
        navigate(`/edition/buildings?id=${marker.id}&type=${marker.type}`);
      } else if (activeTool === 'delete') {
        openDeleteMarkerAlert(marker);
      }
    },
    [activeTool, navigate, openDeleteMarkerAlert],
  );

  // Handle Tool selection from Panel
  const handleSelectTool = useCallback(
    (tool: EditorMapTool) => {
      if (tool === 'inspect' && selectedMarker) {
        navigate(`/edition/buildings?id=${selectedMarker.id}&type=${selectedMarker.type}`);
        return;
      }
      if (tool === 'delete' && selectedMarker) {
        openDeleteMarkerAlert(selectedMarker);
        return;
      }
      setActiveTool(tool);
    },
    [navigate, selectedMarker, openDeleteMarkerAlert],
  );

  // Marker Drag End (triggered in 'move' mode)
  const handleMarkerDragEnd = useCallback(
    (marker: MapMarkerItem, coords: [number, number]) => {
      const [lng, lat] = coords;
      setSelectedMarker(marker);

      const entityId = marker.id;
      const entityName = marker.name;

      if (marker.type === 'building') {
        updateBuildingLocation.mutate(
          { id: entityId, latitude: lat, longitude: lng },
          {
            onSuccess: () => {
              notifyEditor(`Ubicación de "${entityName}" actualizada con éxito.`);
            },
            onError: (err) => {
              notifyEditor(`Error al mover "${entityName}": ${err.message}`, 'error');
            },
          },
        );
      } else {
        updateStructureLocation.mutate(
          { id: entityId, latitude: lat, longitude: lng },
          {
            onSuccess: () => {
              notifyEditor(`Ubicación de "${entityName}" actualizada con éxito.`);
            },
            onError: (err) => {
              notifyEditor(`Error al mover "${entityName}": ${err.message}`, 'error');
            },
          },
        );
      }
    },
    [updateBuildingLocation, updateStructureLocation, notifyEditor],
  );

  // Submit creation
  const handleSaveCreate = async () => {
    if (!pendingCoords || !newEntityName.trim() || !createCampusId) return;
    const [lng, lat] = pendingCoords;

    if (newEntityType === 'building') {
      let photoUrl: string | null = null;
      if (newBuildingFiles.length > 0) {
        setIsCompressingPhotos(true);
        try {
          const compressedUrls = await compressImagesToWebpDataUrls(newBuildingFiles);
          photoUrl = serializeBuildingPhotos(compressedUrls);
        } finally {
          setIsCompressingPhotos(false);
        }
      }

      createBuilding.mutate(
        {
          campusId: createCampusId,
          categoryId: newCategoryId || null,
          name: newEntityName.trim(),
          floorsCount: Math.max(1, newFloorsCount),
          latitude: lat,
          longitude: lng,
          photoUrl,
        },
        {
          onSuccess: (created) => {
            setIsCreateOpen(false);
            setActiveTool('none');
            notifyEditor(`Edificio "${created.name}" creado con éxito.`);
          },
        },
      );
    } else {
      createStructure.mutate(
        {
          campusId: createCampusId,
          categoryId: newCategoryId || null,
          name: newEntityName.trim(),
          latitude: lat,
          longitude: lng,
        },
        {
          onSuccess: (created) => {
            setIsCreateOpen(false);
            setActiveTool('none');
            notifyEditor(`Estructura "${created.name}" creada con éxito.`);
          },
        },
      );
    }
  };

  // Determine cursor mode
  const cursorMode =
    activeTool === 'create'
      ? 'crosshair'
      : activeTool === 'move'
      ? 'grab'
      : activeTool === 'inspect' || activeTool === 'delete'
      ? 'pointer'
      : 'default';

  // Centered top action banner (vertically aligned with Campus select)
  const topBanner =
    activeTool !== 'none' ? (
      <div className="h-14 flex items-center pointer-events-auto">
        <div className="bg-page-dark/95 text-white shadow-xl px-5 py-2.5 rounded-xl flex items-center gap-4 border border-white/10 backdrop-blur-md">
          <span className="text-xs font-bold tracking-wide">
            {activeTool === 'create' &&
              'Haz clic en el mapa para ubicar un nuevo marcador'}
            {activeTool === 'inspect' &&
              'Haz clic en un marcador para editar sus detalles'}
            {activeTool === 'move' &&
              'Arrastra cualquier marcador a su nueva posición'}
            {activeTool === 'delete' &&
              'Haz clic en el marcador que deseas borrar'}
          </span>

          <Button
            size="sm"
            variant="outline"
            color="white"
            className="!w-auto !px-3 !py-1 text-xs border-white/20 text-white hover:bg-white/10"
            onClick={() => setActiveTool('none')}
          >
            Cancelar
          </Button>
        </div>
      </div>
    ) : null;

  return (
    <div className="w-full h-full relative overflow-hidden">
      <EditorMapCanvas
        topMessage={topBanner}
        selectedMarkerId={selectedMarker?.id ?? null}
        onMarkerClick={handleMarkerClick}
        onMapClick={handleMapClick}
        markersDraggable={activeTool === 'move'}
        onMarkerDragEnd={handleMarkerDragEnd}
        cursorMode={cursorMode}
        onCampusChange={handleCampusChange}
      >
        {/* Bottom Left Toolbar with Dynamic Actions & Info Card */}
        <div className="absolute bottom-6 left-6 z-20">
          <MapEditorPanel
            activeTool={activeTool}
            onSelectTool={handleSelectTool}
            selectedMarker={selectedMarker}
            onDeselect={() => {
              setSelectedMarker(null);
              setActiveTool('none');
            }}
          />
        </div>
      </EditorMapCanvas>

      {/* Modal: Create Building or Structure */}
      <ModalOverlay isOpen={isCreateOpen} onClose={() => setIsCreateOpen(false)}>
        <div className="w-[min(28rem,calc(100vw-2rem))] max-h-[calc(100vh-3rem)] overflow-y-auto bg-white rounded-xl p-6 shadow-2xl flex flex-col gap-4">
          <div className="flex items-center justify-between pb-2 border-b border-gray-100">
            <h3 className="text-lg font-extrabold text-gray-800 uppercase tracking-tight">
              Nuevo Marcador en el Mapa
            </h3>
          </div>

          <div className="flex flex-col gap-3">
            {/* Coordinates Badge */}
            {pendingCoords && (
              <div className="text-[11px] text-gray-500 bg-gray-50 p-2.5 rounded-xl border border-gray-100 flex items-center justify-between">
                <span className="font-semibold">Coordenadas seleccionadas:</span>
                <span className="text-page-blue font-bold">
                  {pendingCoords[1].toFixed(5)}, {pendingCoords[0].toFixed(5)}
                </span>
              </div>
            )}

            {/* Entity Type Toggle */}
            <div className="flex flex-col gap-1.5">
              <label className="text-xs font-bold text-gray-700 uppercase">
                Tipo de elemento
              </label>
              <div className="grid grid-cols-2 gap-2">
                <button
                  type="button"
                  onClick={() => setNewEntityType('building')}
                  className={`py-2 px-3 rounded-xl font-bold text-xs flex items-center justify-center gap-2 border transition-all cursor-pointer ${
                    newEntityType === 'building'
                      ? 'bg-page-blue text-white border-page-blue shadow-sm'
                      : 'bg-gray-50 text-gray-700 border-gray-200 hover:bg-gray-100'
                  }`}
                >
                  <BuildingIcon className="w-4 h-4" />
                  Edificio
                </button>

                <button
                  type="button"
                  onClick={() => setNewEntityType('structure')}
                  className={`py-2 px-3 rounded-xl font-bold text-xs flex items-center justify-center gap-2 border transition-all cursor-pointer ${
                    newEntityType === 'structure'
                      ? 'bg-page-blue text-white border-page-blue shadow-sm'
                      : 'bg-gray-50 text-gray-700 border-gray-200 hover:bg-gray-100'
                  }`}
                >
                  <CubeIcon className="w-4 h-4" />
                  Estructura
                </button>
              </div>
            </div>

            {/* Campus Select */}
            <div className="flex flex-col gap-1.5">
              <label className="text-xs font-bold text-gray-700 uppercase">
                Campus asignado
              </label>
              <select
                className="w-full rounded-xl border border-gray-200 p-3 text-sm font-semibold text-gray-800 focus:outline-none focus:border-page-blue"
                value={createCampusId}
                onChange={(e) => setCreateCampusId(e.target.value)}
              >
                {(campuses ?? []).map((c) => (
                  <option key={c.id} value={c.id}>
                    {c.name}
                  </option>
                ))}
              </select>
            </div>

            {/* Name Input */}
            <div className="flex flex-col gap-1.5">
              <label className="text-xs font-bold text-gray-700 uppercase">
                {newEntityType === 'building' ? 'Nombre del edificio' : 'Nombre de la estructura'}
              </label>
              <Input
                placeholder={
                  newEntityType === 'building'
                    ? 'Ej: Pabellón C, Edificio San Francisco'
                    : 'Ej: Cancha de Fútbol, Quincho, Estacionamiento Central'
                }
                value={newEntityName}
                onChange={(e) => setNewEntityName(e.target.value)}
              />
            </div>

            {/* Building Specific: Floors Count */}
            {newEntityType === 'building' && (
              <div className="flex flex-col gap-1.5">
                <label className="text-xs font-bold text-gray-700 uppercase">
                  Cantidad de pisos
                </label>
                <Input
                  type="number"
                  min={1}
                  max={50}
                  value={newFloorsCount}
                  onChange={(e) => setNewFloorsCount(Math.max(1, parseInt(e.target.value, 10) || 1))}
                />
              </div>
            )}

            <div className="flex flex-col gap-1.5">
              <label className="text-xs font-bold text-gray-700 uppercase">
                Categoría / Filtro
              </label>
              <select
                className="w-full rounded-xl border border-gray-200 p-3 text-sm font-semibold text-gray-800 focus:outline-none focus:border-page-blue"
                value={newCategoryId}
                onChange={(e) => setNewCategoryId(e.target.value)}
              >
                <option value="">Sin categoría</option>
                {(categories ?? []).map((cat) => (
                  <option key={cat.id} value={cat.id}>
                    {cat.name}
                  </option>
                ))}
              </select>
            </div>

            {newEntityType === 'building' && (
              <div className="flex flex-col gap-1.5">
                <label className="text-xs font-bold text-gray-700 uppercase">
                  Imágenes del edificio (opcional, máx. 3)
                </label>
                <FileUpload
                  maxFiles={3}
                  label="ARRASTRA IMÁGENES AQUÍ"
                  height="h-40"
                  onFilesChange={setNewBuildingFiles}
                />
              </div>
            )}

            {(createBuilding.isError || createStructure.error) && (
              <span className="text-xs text-page-red">
                {createBuilding.error?.message || createStructure.error?.message}
              </span>
            )}
          </div>

          <div className="flex gap-2 pt-2 border-t border-gray-100">
            <Button
              color="blue"
              variant="solid"
              className="flex-1"
              onClick={handleSaveCreate}
              disabled={
                !newEntityName.trim() ||
                !createCampusId ||
                createBuilding.isPending ||
                createStructure.isPending ||
                isCompressingPhotos
              }
            >
              {isCompressingPhotos || createBuilding.isPending || createStructure.isPending
                ? 'Creando...'
                : 'Crear marcador'}
            </Button>
            <Button
              variant="outline"
              color="gray"
              className="!w-auto px-4"
              onClick={() => setIsCreateOpen(false)}
            >
              Cancelar
            </Button>
          </div>
        </div>
      </ModalOverlay>
    </div>
  );
};
