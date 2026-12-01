import { useEffect, useMemo, useState } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import { Select } from '../components/ui/Select';
import { Button } from '../components/ui/Button';
import { SearchInput } from '../components/ui/SearchInput';
import { CloseButton } from '../components/ui/ExitButton';
import { Panel } from '../components/layout/Panel';
import { EmptyState } from '../components/ui/EmptyState';
import { LoadingSpinner } from '../components/ui/LoadingSpinner';
import { Pagination } from '../components/ui/Pagination';
import { ModalOverlay } from '../components/layout/ModalOverlay';
import { ObjectReportCard } from '../modules/objects/ObjectReportCard';
import { ChangeObjectStatusModal } from '../modules/objects/ChangeObjectStatusModal';
import {
  ReportLostObjectCard,
  type ReportLostObjectData,
} from '../modules/objects/ReportLostObjectCard';
import { useLostObjects, useCreateLostObject, useDeleteLostObject } from '../hooks/useLostObjects';
import { useAuthState } from '../states/authState';
import { useUiState } from '../states/uiState';
import { RoleGuard } from '../router/RoleGuard';
import { Role } from '../constants/role';
import { useCampuses, useStructures, useBuildingLocations } from '../hooks/useCampus';
import { useUsers } from '../hooks/useUsers';
import {
  LostObjectStatus,
  LOST_OBJECT_STATUS_COLORS,
  LOST_OBJECT_STATUS_LABELS,
} from '../constants/lostObjectsStatus';
import { formatRelativeTime } from '../utils/date';
import type { LostObjectSearchParams } from '../dtos/incident/objects/LostObjectSearchParams';
import type { LostObjectDto } from '../dtos/incident/objects/LostObjectDto';

import SearchIcon from '../assets/svg/icons/icon_search.svg?react';
import BuildingIcon from '../assets/svg/icons/icon_building.svg?react';
import SortIcon from '../assets/svg/icons/icon_sort.svg?react';
import FilterIcon from '../assets/svg/icons/icon_filter.svg?react';
import PlusIcon from '../assets/svg/icons/icon_plus.svg?react';

const PAGE_SIZE = 10;

type LostObjectPrefill = { campusId?: string; structureName?: string };

export const ObjectsView = () => {
  const [searchQuery, setSearchQuery] = useState('');
  const [debouncedQuery, setDebouncedQuery] = useState('');
  const [campusId, setCampusId] = useState('');
  const [structureId, setStructureId] = useState('');
  const [sortOrder, setSortOrder] = useState('reciente');
  const [statusFilter, setStatusFilter] = useState('');
  const [isFiltersPanelOpen, setIsFiltersPanelOpen] = useState(false);
  const [page, setPage] = useState(1);
  const location = useLocation();
  const navigate = useNavigate();
  const [prefill, setPrefill] = useState<LostObjectPrefill | null>(
    () => (location.state as LostObjectPrefill | null) ?? null,
  );
  const [isCreateOpen, setIsCreateOpen] = useState(() => !!prefill?.structureName);

  const { data: campuses = [] } = useCampuses();
  const { data: structures = [] } = useStructures();
  const { data: buildings = [] } = useBuildingLocations();
  const { data: users = [] } = useUsers();
  const createLostObject = useCreateLostObject();
  const deleteLostObject = useDeleteLostObject();
  const currentUser = useAuthState((state) => state.user);
  const showAlert = useUiState((state) => state.showAlert);
  const openUserProfile = useUiState((state) => state.openUserProfile);
  const canManageStatus =
    currentUser?.role === Role.Admin || currentUser?.role === Role.ObjectsOfficer;
  const canDeleteObject = canManageStatus;
  const [selectedStatusObject, setSelectedStatusObject] = useState<LostObjectDto | null>(null);

  const handleRequestDeleteObject = (lostObject: LostObjectDto) => {
    showAlert({
      title: 'Eliminar objeto perdido',
      description: `¿Estás seguro de que deseas eliminar el objeto "${
        lostObject.title || 'Objeto perdido'
      }"? Esta acción no se puede deshacer.`,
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
          onClick: () => {
            if (!lostObject.id) return;
            deleteLostObject.mutate(lostObject.id);
          },
        },
      ],
    });
  };

  useEffect(() => {
    const timeout = setTimeout(() => {
      setDebouncedQuery(searchQuery.trim());
      setPage(1);
    }, 300);

    return () => clearTimeout(timeout);
  }, [searchQuery]);

  const params = useMemo<LostObjectSearchParams>(
    () => ({
      title: debouncedQuery || undefined,
      structureId: structureId || undefined,
      status: statusFilter === '' ? undefined : (Number(statusFilter) as LostObjectStatus),
      sortBy: 'ReportedAt',
      descending: sortOrder === 'reciente',
      page,
      pageSize: PAGE_SIZE,
    }),
    [debouncedQuery, structureId, statusFilter, sortOrder, page],
  );

  const { data, isLoading, isError, error } = useLostObjects(params);

  const locationsById = useMemo(() => {
    const map = new Map<string, { id: string; name: string; campusId?: string; isBuilding: boolean }>();
    buildings.forEach((b) => map.set(b.id, { id: b.id, name: b.name, campusId: b.metadata?.campusId, isBuilding: true }));
    structures.forEach((s) => map.set(s.id, { id: s.id, name: s.name, campusId: s.campusId, isBuilding: false }));
    return map;
  }, [buildings, structures]);

  const visibleObjects = useMemo(() => {
    const items = data?.items ?? [];
    if (!campusId) return items;
    return items.filter((lostObject) => {
      if (!lostObject.structureId) return false;
      const location = locationsById.get(lostObject.structureId);
      return location?.campusId === campusId;
    });
  }, [data?.items, campusId, locationsById]);

  const campusNames = useMemo(
    () => new Map(campuses.map((campus) => [campus.id, campus.name])),
    [campuses],
  );

  const usersById = useMemo(
    () => new Map(users.map((user) => [user.id, user])),
    [users],
  );

  const sortOptions = [
    { value: 'reciente', label: 'Reciente' },
    { value: 'antiguo', label: 'Antiguo' },
  ];

  const campusOptions = [
    { value: '', label: 'Todos los campus' },
    ...campuses.map((campus) => ({ value: campus.id, label: campus.name })),
  ];

  const structureOptions = [
    { value: '', label: 'Todos los lugares' },
    ...Array.from(locationsById.values())
      .filter((loc) => !campusId || loc.campusId === campusId)
      .map((loc) => ({
        value: loc.id,
        label: loc.name,
      })),
  ];

  const statusOptions = [
    { value: '', label: 'Todos los estados' },
    { value: String(LostObjectStatus.Pending), label: 'Pendiente' },
    { value: String(LostObjectStatus.InProcess), label: 'En proceso' },
    { value: String(LostObjectStatus.Resolved), label: 'Resuelto' },
    { value: String(LostObjectStatus.Canceled), label: 'Cancelado' },
  ];

  const handleCampusChange = (value: string) => {
    setCampusId(value);
    setStructureId('');
    setPage(1);
  };

  const handleStructureChange = (value: string) => {
    setStructureId(value);
    setPage(1);
  };

  const handleSortChange = (value: string) => {
    setSortOrder(value);
    setPage(1);
  };

  const handleStatusChange = (value: string) => {
    setStatusFilter(value);
    setPage(1);
  };

  const handleClearFilters = () => {
    setSortOrder('reciente');
    setStatusFilter('');
    setCampusId('');
    setStructureId('');
    setPage(1);
  };

  const hasActiveFilters =
    sortOrder !== 'reciente' || Boolean(statusFilter) || Boolean(campusId) || Boolean(structureId);

  const isAuthenticated = useAuthState((state) => state.isAuthenticated);

  useEffect(() => {
    if (prefill) {
      navigate(location.pathname, { replace: true, state: null });
    }
  }, [prefill, navigate, location.pathname]);

  const openCreate = () => {
    if (!isAuthenticated) {
      navigate('/login');
      return;
    }
    setPrefill(null);
    createLostObject.reset();
    setIsCreateOpen(true);
  };

  const closeCreate = () => {
    setIsCreateOpen(false);
    setPrefill(null);
  };

  const handlePublish = (lostObject: ReportLostObjectData) => {
    createLostObject.mutate(
      {
        title: lostObject.title,
        description: lostObject.description ?? '',
        status: LostObjectStatus.Pending,
        structureId: lostObject.structureId,
        files: lostObject.files,
      },
      {
        onSuccess: () => {
          setIsCreateOpen(false);
          setPage(1);
        },
      },
    );
  };

  return (
    <div className="min-h-screen bg-transparent flex flex-col relative overflow-x-hidden">
      {/* Top header bar */}
      <div className="w-full bg-transparent px-6 pt-6 pb-2 flex flex-wrap items-end justify-end gap-4">
        <div className="w-full sm:w-80">
          <SearchInput
            label="Búsqueda"
            placeholder="Buscar Pérdida..."
            value={searchQuery}
            onChange={setSearchQuery}
            icon={<SearchIcon className="w-5 h-5 text-gray-500" />}
            showSuggestions={false}
          />
        </div>

        <Button
          type="button"
          variant="solid"
          color={isFiltersPanelOpen ? 'blue' : 'white'}
          size="md"
          onClick={() => setIsFiltersPanelOpen((prev) => !prev)}
          title={isFiltersPanelOpen ? 'Cerrar filtros' : 'Abrir filtros'}
          className={`!w-auto px-6 h-[50px] flex items-center justify-center gap-2 whitespace-nowrap ${
            isFiltersPanelOpen ? '' : '!text-page-blue'
          }`}
        >
          <FilterIcon className="w-5 h-5" /> FILTRAR
        </Button>

        <RoleGuard allowedRoles={[Role.ObjectsOfficer, Role.Admin]}>
          <div>
            <Button
              variant="solid"
              color="blue"
              size="md"
              onClick={openCreate}
              className="!w-auto px-6 h-[50px] flex items-center justify-center gap-2 whitespace-nowrap"
            >
              <PlusIcon className="w-5 h-5 stroke-[3]" /> PUBLICAR
            </Button>
          </div>
        </RoleGuard>
      </div>

      {/* Main Content Area */}
      <div className="p-6 flex-1 flex items-start gap-6 relative">
        {isLoading ? (
          <div className="flex-1 flex items-center justify-center p-12">
            <LoadingSpinner size="lg" text="Cargando objetos perdidos..." />
          </div>
        ) : isError ? (
          <div className="flex-1 flex items-center justify-center p-12">
            <EmptyState message={error?.message ?? 'No se pudieron cargar los objetos perdidos.'} />
          </div>
        ) : !data || visibleObjects.length === 0 ? (
          <div className="flex-1 flex items-center justify-center p-12">
            <EmptyState message="No hay objetos perdidos que coincidan con los filtros." />
          </div>
        ) : (
          <>
            <div className="flex-1 grid grid-cols-[repeat(auto-fill,minmax(min(100%,38rem),38rem))] justify-center content-start gap-6">
              {visibleObjects.map((lostObject, index) => {
                const reporter = lostObject.userRefId
                  ? usersById.get(lostObject.userRefId)
                  : undefined;
                const location = locationsById.get(lostObject.structureId);
                const buildingName = location?.name ?? 'Sin ubicación';
                const campusName = location?.campusId ? campusNames.get(location.campusId) : undefined;

                return (
                  <ObjectReportCard
                    key={lostObject.id ?? `${lostObject.title}-${index}`}
                    className="!w-full max-w-[38rem]"
                    title={lostObject.title}
                    status={LOST_OBJECT_STATUS_LABELS[lostObject.status]}
                    statusColor={LOST_OBJECT_STATUS_COLORS[lostObject.status]}
                    photoUrl={lostObject.photoUrl}
                    photoUrls={lostObject.photoUrls}
                    campus={campusName}
                    building={buildingName}
                    onStatusChangeClick={
                      canManageStatus ? () => setSelectedStatusObject(lostObject) : undefined
                    }
                    onDeleteClick={
                      canDeleteObject ? () => handleRequestDeleteObject(lostObject) : undefined
                    }
                    actions={[
                      {
                        title: reporter ? `Reportado por ${reporter.name}` : 'Reportado por Usuario',
                        subtitle: formatRelativeTime(lostObject.reportedAt),
                        avatarSrc: reporter?.avatar,
                        onClick: lostObject.userRefId
                          ? () => openUserProfile(lostObject.userRefId)
                          : undefined,
                      },
                    ]}
                  />
                );
              })}
            </div>

            <Pagination
              currentPage={data.page}
              totalPages={data.totalPages}
              onPageChange={setPage}
              className="sticky top-6"
            />
          </>
        )}

        {/* Right Slide-in Filters Panel (Map-style) */}
        <div
          className={`fixed top-28 right-6 z-40 w-[calc(100%-2rem)] sm:w-[24rem] lg:w-[28.25rem] max-w-[28.25rem] transition-transform duration-500 ${
            isFiltersPanelOpen ? 'translate-x-0' : 'translate-x-[150%]'
          }`}
        >
          <Panel
            withUctBorder={false}
            size="lg"
            outerClassName="w-full shadow-2xl"
            innerClassName="p-5 flex flex-col gap-4"
          >
            {/* Header */}
            <div className="flex items-center justify-between gap-2 flex-shrink-0">
              <div className="flex items-center gap-3">
                <FilterIcon className="w-7 h-7 shrink-0 text-page-blue" />
                <h2 className="text-xl font-bold text-gray-800 leading-tight uppercase tracking-tight">
                  Filtros
                </h2>
              </div>

              <div className="flex items-center gap-2">
                {hasActiveFilters && (
                  <button
                    type="button"
                    onClick={handleClearFilters}
                    className="text-xs font-bold text-page-blue hover:underline cursor-pointer"
                  >
                    Limpiar
                  </button>
                )}
                <CloseButton
                  variant="ghost"
                  size="lg"
                  onClick={() => setIsFiltersPanelOpen(false)}
                />
              </div>
            </div>

            {/* Filter Selects */}
            <div className="flex flex-col gap-4">
              <Select
                label="Ordenar por"
                labelColor="text-gray-700"
                options={sortOptions}
                value={sortOrder}
                onChange={handleSortChange}
                icon={<SortIcon className="w-5 h-5 text-gray-700" />}
              />

              <Select
                label="Estado"
                labelColor="text-gray-700"
                options={statusOptions}
                value={statusFilter}
                onChange={handleStatusChange}
                icon={<FilterIcon className="w-5 h-5 text-gray-700" />}
              />

              <Select
                label="Campus"
                labelColor="text-gray-700"
                options={campusOptions}
                value={campusId}
                onChange={handleCampusChange}
                icon={<BuildingIcon className="w-5 h-5 text-gray-700" />}
              />

              <Select
                label="Edificio"
                labelColor="text-gray-700"
                options={structureOptions}
                value={structureId}
                onChange={handleStructureChange}
                icon={<BuildingIcon className="w-5 h-5 text-gray-700" />}
              />
            </div>
          </Panel>
        </div>
      </div>

      <ModalOverlay isOpen={isCreateOpen} onClose={closeCreate}>
        <ReportLostObjectCard
          isSubmitting={createLostObject.isPending}
          error={createLostObject.error?.message ?? null}
          onPublish={handlePublish}
          onDiscard={closeCreate}
          initialCampusId={prefill?.campusId}
          initialStructureName={prefill?.structureName}
        />
      </ModalOverlay>

      <ChangeObjectStatusModal
        isOpen={!!selectedStatusObject}
        onClose={() => setSelectedStatusObject(null)}
        lostObject={selectedStatusObject}
      />
    </div>
  );
};
