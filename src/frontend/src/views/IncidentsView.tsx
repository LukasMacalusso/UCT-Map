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
import { IncidentCard } from '../modules/incidents/IncidentCard';
import { ChangeReportStatusModal } from '../modules/incidents/ChangeReportStatusModal';
import { PublishReportCard, type PublishIncidentReportData } from '../modules/incidents/PublishReportCard';
import {
  useReports,
  useCreateReport,
  useArchiveReport,
  useDeleteReport,
} from '../hooks/useReports';
import { useAuthState } from '../states/authState';
import { useUiState } from '../states/uiState';
import { RoleGuard } from '../router/RoleGuard';
import { Role, ROLES } from '../constants/role';
import { useCampuses, useStructures, useBuildingLocations } from '../hooks/useCampus';
import { useUsers } from '../hooks/useUsers';
import { ComplaintStatus } from '../constants/complaintStatus';
import {
  TicketStatus,
  TICKET_STATUS_COLORS,
  TICKET_STATUS_LABELS,
} from '../constants/ticketStatus';
import { formatRelativeTime } from '../utils/date';
import type { ReportSearchParams } from '../dtos/incident/reports/ReportSearchParams';
import type { ReportDto } from '../dtos/incident/reports/ReportDto';

import SearchIcon from '../assets/svg/icons/icon_search.svg?react';
import BuildingIcon from '../assets/svg/icons/icon_building.svg?react';
import SortIcon from '../assets/svg/icons/icon_sort.svg?react';
import FilterIcon from '../assets/svg/icons/icon_filter.svg?react';
import PlusIcon from '../assets/svg/icons/icon_plus.svg?react';

const PAGE_SIZE = 10;

type ReportPrefill = { campusId?: string; structureName?: string };

export const IncidentsView = () => {
  const [searchQuery, setSearchQuery] = useState('');
  const [sortOrder, setSortOrder] = useState('reciente');
  const [archiveFilter, setArchiveFilter] = useState<'activos' | 'archivados'>('activos');
  const [campusId, setCampusId] = useState('');
  const [structureId, setStructureId] = useState('');
  const [isFiltersPanelOpen, setIsFiltersPanelOpen] = useState(false);
  const [page, setPage] = useState(1);
  const location = useLocation();
  const navigate = useNavigate();
  const [prefill, setPrefill] = useState<ReportPrefill | null>(
    () => (location.state as ReportPrefill | null) ?? null,
  );
  const [isCreateOpen, setIsCreateOpen] = useState(() => !!prefill?.structureName);

  const { data: campuses = [] } = useCampuses();
  const { data: structures = [] } = useStructures();
  const { data: buildings = [] } = useBuildingLocations();
  const { data: users = [] } = useUsers();
  const createReport = useCreateReport();
  const archiveReport = useArchiveReport();
  const deleteReport = useDeleteReport();
  const currentUser = useAuthState((state) => state.user);
  const showAlert = useUiState((state) => state.showAlert);
  const openUserProfile = useUiState((state) => state.openUserProfile);
  const canManageStatus =
    currentUser?.role === Role.Admin || currentUser?.role === Role.ComplaintsOfficer;
  const canArchiveReport = canManageStatus;
  const canDeleteReport = canManageStatus;
  const [selectedStatusReport, setSelectedStatusReport] = useState<ReportDto | null>(null);

  const handleRequestArchiveReport = (report: ReportDto) => {
    const nextIsActive = !report.isActive;
    showAlert({
      title: nextIsActive ? 'Desarchivar reporte' : 'Archivar reporte',
      description: nextIsActive
        ? `¿Deseas volver a activar el reporte "${report.complaintDetails?.title || 'Reporte'}"?`
        : `¿Deseas archivar el reporte "${report.complaintDetails?.title || 'Reporte'}"? Podrás consultarlo filtrando por reportes archivados.`,
      initialDurationMs: 0,
      options: [
        {
          label: 'Cancelar',
          color: 'gray',
          onClick: () => {},
        },
        {
          label: nextIsActive ? 'Sí, desarchivar' : 'Sí, archivar',
          color: 'blue',
          onClick: () => {
            if (!report.id) return;
            archiveReport.mutate({ id: report.id, isActive: nextIsActive });
          },
        },
      ],
    });
  };

  const handleRequestDeleteReport = (report: ReportDto) => {
    showAlert({
      title: 'Eliminar reporte',
      description: `¿Estás seguro de que deseas eliminar el reporte "${
        report.complaintDetails?.title || 'Reporte'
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
            if (!report.id) return;
            deleteReport.mutate(report.id);
          },
        },
      ],
    });
  };

  const params = useMemo<ReportSearchParams>(
    () => ({
      structureRefId: structureId || undefined,
      isActive: canArchiveReport ? archiveFilter === 'activos' : true,
      sortBy: 'ReportedAt',
      descending: sortOrder === 'reciente',
      page,
      pageSize: PAGE_SIZE,
    }),
    [structureId, canArchiveReport, archiveFilter, sortOrder, page],
  );

  const { data, isLoading, isError, error } = useReports(params);

  const locationsById = useMemo(() => {
    const map = new Map<string, { id: string; name: string; campusId?: string; isBuilding: boolean }>();
    buildings.forEach((b) => map.set(b.id, { id: b.id, name: b.name, campusId: b.metadata?.campusId, isBuilding: true }));
    structures.forEach((s) => map.set(s.id, { id: s.id, name: s.name, campusId: s.campusId, isBuilding: false }));
    return map;
  }, [buildings, structures]);

  const visibleReports = useMemo(() => {
    const normalizedSearch = searchQuery.trim().toLowerCase();
    const items = (data?.items ?? []).filter((report) => report.complaintDetails != null);

    return items.filter((report) => {
      if (campusId) {
        if (!report.structureRefId) return false;
        const loc = locationsById.get(report.structureRefId);
        if (loc?.campusId !== campusId) return false;
      }

      if (normalizedSearch) {
        const title = report.complaintDetails?.title?.toLowerCase() ?? '';
        const description = report.complaintDetails?.description?.toLowerCase() ?? '';
        const locName = report.structureRefId
          ? (locationsById.get(report.structureRefId)?.name.toLowerCase() ?? '')
          : '';
        if (
          !title.includes(normalizedSearch) &&
          !description.includes(normalizedSearch) &&
          !locName.includes(normalizedSearch)
        ) {
          return false;
        }
      }

      return true;
    });
  }, [data?.items, campusId, locationsById, searchQuery]);

  const campusNames = useMemo(
    () => new Map(campuses.map((campus) => [campus.id, campus.name])),
    [campuses],
  );

  const locationNames = useMemo(
    () => new Map(Array.from(locationsById.values()).map((loc) => [loc.id, loc.name])),
    [locationsById],
  );

  const usersById = useMemo(() => new Map(users.map((user) => [user.id, user])), [users]);

  const sortOptions = [
    { value: 'reciente', label: 'Reciente' },
    { value: 'antiguo', label: 'Antiguo' },
  ];

  const archiveOptions = [
    { value: 'activos', label: 'Activos' },
    { value: 'archivados', label: 'Archivados' },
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

  const handleSearchChange = (value: string) => {
    setSearchQuery(value);
    setPage(1);
  };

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

  const handleArchiveFilterChange = (value: string) => {
    setArchiveFilter(value as 'activos' | 'archivados');
    setPage(1);
  };

  const handleClearFilters = () => {
    setSortOrder('reciente');
    setArchiveFilter('activos');
    setCampusId('');
    setStructureId('');
    setPage(1);
  };

  const hasActiveFilters =
    sortOrder !== 'reciente' ||
    (canArchiveReport && archiveFilter !== 'activos') ||
    Boolean(campusId) ||
    Boolean(structureId);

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
    createReport.reset();
    setIsCreateOpen(true);
  };

  const closeCreate = () => {
    setIsCreateOpen(false);
    setPrefill(null);
  };

  const handlePublish = (report: PublishIncidentReportData) => {
    createReport.mutate(
      {
        structureRefId: report.structureId,
        ticketType: TicketStatus.Pending,
        isActive: true,
        reportedAt: new Date().toISOString(),
        complaint: {
          title: report.title,
          description: report.description,
          status: ComplaintStatus.Claim,
        },
        files: report.files,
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
            placeholder="Buscar reporte..."
            value={searchQuery}
            onChange={handleSearchChange}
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

        <RoleGuard allowedRoles={ROLES}>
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
            <LoadingSpinner size="lg" text="Cargando reportes..." />
          </div>
        ) : isError ? (
          <div className="flex-1 flex items-center justify-center p-12">
            <EmptyState message={error?.message ?? 'No se pudieron cargar los reportes.'} />
          </div>
        ) : !data || visibleReports.length === 0 ? (
          <div className="flex-1 flex items-center justify-center p-12">
            <EmptyState message="No hay reportes que coincidan con los filtros." />
          </div>
        ) : (
          <>
            <div className="flex-1 grid grid-cols-[repeat(auto-fill,minmax(min(100%,24rem),24rem))] justify-center content-start gap-6">
              {visibleReports.map((report) => {
                const reporter = usersById.get(report.userRefId);
                const location = report.structureRefId
                  ? locationsById.get(report.structureRefId)
                  : undefined;
                const buildingName = location?.name ?? 'Sin ubicación';
                const campusName = location?.campusId
                  ? campusNames.get(location.campusId)
                  : undefined;
                const photoUrls = (report.complaintDetails?.photos ?? [])
                  .map((photo) => photo.url)
                  .filter(Boolean);

                return (
                  <IncidentCard
                    key={report.id}
                    className="!w-full max-w-[24rem]"
                    campus={campusName}
                    location={buildingName}
                    status={TICKET_STATUS_LABELS[report.ticketType] ?? 'SIN ESTADO'}
                    statusColor={TICKET_STATUS_COLORS[report.ticketType] ?? 'gray'}
                    photoUrl={photoUrls[0]}
                    photoUrls={photoUrls}
                    title={report.complaintDetails?.title ?? 'Reporte sin título'}
                    reporterName={reporter?.name ?? 'Usuario'}
                    reporterAvatar={reporter?.avatar}
                    reportTime={formatRelativeTime(report.reportedAt)}
                    description={report.complaintDetails?.description ?? 'Sin descripción'}
                    onReporterClick={
                      report.userRefId ? () => openUserProfile(report.userRefId) : undefined
                    }
                    onStatusChangeClick={
                      canManageStatus ? () => setSelectedStatusReport(report) : undefined
                    }
                    isArchived={!report.isActive}
                    onArchiveClick={
                      canArchiveReport ? () => handleRequestArchiveReport(report) : undefined
                    }
                    onDeleteClick={
                      canDeleteReport ? () => handleRequestDeleteReport(report) : undefined
                    }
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

              <RoleGuard allowedRoles={[Role.Admin, Role.ComplaintsOfficer]}>
                <Select
                  label="Visibilidad"
                  labelColor="text-gray-700"
                  options={archiveOptions}
                  value={archiveFilter}
                  onChange={handleArchiveFilterChange}
                  icon={<FilterIcon className="w-5 h-5 text-gray-700" />}
                />
              </RoleGuard>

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
        <PublishReportCard
          isSubmitting={createReport.isPending}
          error={createReport.error?.message ?? null}
          onPublish={handlePublish}
          onDiscard={closeCreate}
          initialCampusId={prefill?.campusId}
          initialStructureName={prefill?.structureName}
        />
      </ModalOverlay>

      <ChangeReportStatusModal
        isOpen={!!selectedStatusReport}
        onClose={() => setSelectedStatusReport(null)}
        report={selectedStatusReport}
        locationName={
          (selectedStatusReport?.structureRefId &&
            locationNames.get(selectedStatusReport.structureRefId)) ||
          undefined
        }
      />
    </div>
  );
};
