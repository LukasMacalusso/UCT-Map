import { useMemo } from 'react';
import { useUiState } from '../../states/uiState';
import { useAuthState } from '../../states/authState';
import { ModalOverlay } from './ModalOverlay';
import { TimedActionCard } from '../ui/TimedActionCard';
import {
  UserProfilePanel,
  type UserProfileMeetingItem,
} from '../../modules/global/UserProfilePanel';
import { useNavigate, useLocation } from 'react-router-dom';
import { useReports } from '../../hooks/useReports';
import { useLostObjectsByIds } from '../../hooks/useLostObjects';
import {
  useAllMeetings,
  useStudentMeetings,
  useUpdateMeetingStatus,
  useCancelMeeting,
} from '../../hooks/useSchedule';
import { useStructures } from '../../hooks/useCampus';
import { useUsers } from '../../hooks/useUsers';
import { Role } from '../../constants/role';
import {
  LOST_OBJECT_STATUS_COLORS,
  LOST_OBJECT_STATUS_LABELS,
} from '../../constants/lostObjectsStatus';
import {
  TICKET_STATUS_COLORS,
  TICKET_STATUS_LABELS,
} from '../../constants/ticketStatus';
import { formatRelativeTime } from '../../utils/date';
import {
  addDays,
  formatClock,
  formatLongDate,
  MEETING_STATUS_COLORS,
  MEETING_STATUS_LABELS,
  parseScheduleDate,
  startOfDay,
} from '../../utils/schedule';
import type { ObjectReportCardProps } from '../../modules/objects/ObjectReportCard';
import type { IncidentCardProps } from '../../modules/incidents/IncidentCard';

export const GlobalModals = () => {
  const activePanel = useUiState((state) => state.activePanel);
  const inspectedUserId = useUiState((state) => state.inspectedUserId);
  const closePanel = useUiState((state) => state.closePanel);
  const editorToast = useUiState((state) => state.editorToast);
  const globalAlert = useUiState((state) => state.globalAlert);
  const closeAlert = useUiState((state) => state.closeAlert);
  const user = useAuthState((state) => state.user);
  const logout = useAuthState((state) => state.logout);
  const navigate = useNavigate();
  const location = useLocation();
  const updateMeetingStatus = useUpdateMeetingStatus();
  const cancelMeeting = useCancelMeeting();

  const isProfileModalOpen = activePanel === 'userProfile';
  const isAdmin = user?.role === Role.Admin;

  const { data: structures = [] } = useStructures(undefined, isProfileModalOpen);
  const { data: users = [] } = useUsers(isProfileModalOpen);

  const usersById = useMemo(
    () => new Map(users.map((item) => [item.id, item])),
    [users],
  );

  const targetUser = useMemo(() => {
    if (!inspectedUserId || inspectedUserId === user?.id) return user;
    return usersById.get(inspectedUserId) ?? null;
  }, [inspectedUserId, user, usersById]);

  const isOwnProfile = !inspectedUserId || inspectedUserId === user?.id;
  const isProfileOpen = isProfileModalOpen && !!targetUser;

  const reportParams = useMemo(
    () => ({
      userRefId: targetUser?.id,
      sortBy: 'ReportedAt' as const,
      descending: true,
      page: 1,
      pageSize: 10,
    }),
    [targetUser?.id],
  );

  const { data: reportsPage } = useReports(reportParams, isProfileOpen);

  const userLostObjectIds = useMemo(
    () =>
      (reportsPage?.items ?? [])
        .filter((report) => report.userRefId === targetUser?.id && Boolean(report.lostObjectId))
        .map((report) => report.lostObjectId!),
    [reportsPage?.items, targetUser?.id],
  );

  const { data: userLostObjects = [] } = useLostObjectsByIds(userLostObjectIds, isProfileOpen);

  const studentMeetingsRange = useMemo(() => {
    const today = startOfDay(new Date());
    return {
      from: addDays(today, -30).toISOString(),
      to: addDays(today, 60).toISOString(),
    };
  }, []);

  const { data: allMeetings = [] } = useAllMeetings(
    isProfileOpen && (isAdmin || !isOwnProfile),
  );
  const { data: studentMeetingsData } =
    useStudentMeetings?.(
      targetUser?.id,
      studentMeetingsRange.from,
      studentMeetingsRange.to,
      isProfileOpen && isOwnProfile && !isAdmin,
    ) ?? { data: undefined };

  const meetingsSource =
    isAdmin || !isOwnProfile
      ? allMeetings
      : (studentMeetingsData?.meetings ?? allMeetings);

  const structureNames = useMemo(
    () => new Map(structures.map((structure) => [structure.id, structure.name])),
    [structures],
  );

  const incidentReports = useMemo<IncidentCardProps[]>(() => {
    if (!targetUser || !reportsPage?.items) return [];
    return reportsPage.items
      .filter((report) => report.userRefId === targetUser.id && report.complaintDetails != null)
      .map((report) => {
        const photoUrls = (report.complaintDetails?.photos ?? [])
          .map((photo) => photo.url)
          .filter(Boolean);
        return {
          location:
            (report.structureRefId && structureNames.get(report.structureRefId)) ||
            'Sin ubicación',
          status: TICKET_STATUS_LABELS[report.ticketType] ?? 'SIN ESTADO',
          statusColor: TICKET_STATUS_COLORS[report.ticketType] ?? 'gray',
          photoUrl: photoUrls[0],
          photoUrls,
          title: report.complaintDetails?.title ?? 'Reporte sin título',
          reporterName: targetUser.name,
          reportTime: formatRelativeTime(report.reportedAt),
          reporterAvatar: targetUser.avatar,
          description: report.complaintDetails?.description ?? 'Sin descripción',
        };
      });
  }, [targetUser, reportsPage, structureNames]);

  const objectReports = useMemo<ObjectReportCardProps[]>(() => {
    if (!targetUser) return [];
    return userLostObjects.map((lostObject) => ({
      title: lostObject.title,
      status: LOST_OBJECT_STATUS_LABELS[lostObject.status],
      statusColor: LOST_OBJECT_STATUS_COLORS[lostObject.status],
      photoUrl: lostObject.photoUrl,
      photoUrls: lostObject.photoUrls,
      building: structureNames.get(lostObject.structureId) ?? 'Sin ubicación',
      actions: [
        {
          title: `Reportado por ${targetUser.name}`,
          subtitle: formatRelativeTime(lostObject.reportedAt),
          avatarSrc: targetUser.avatar,
        },
      ],
    }));
  }, [targetUser, userLostObjects, structureNames]);

  const requestedMeetings = useMemo<UserProfileMeetingItem[]>(() => {
    if (!targetUser) return [];
    return meetingsSource
      .filter((meeting) => meeting.studentRefId === targetUser.id)
      .sort(
        (a, b) =>
          parseScheduleDate(b.scheduledAt).getTime() -
          parseScheduleDate(a.scheduledAt).getTime(),
      )
      .map((meeting) => {
        const start = parseScheduleDate(meeting.scheduledAt);
        const end = new Date(start.getTime() + meeting.durationMinutes * 60000);
        const teacher = usersById.get(meeting.teacherRefId);
        const location =
          (meeting.structureRefId && structureNames.get(meeting.structureRefId)) ||
          'Oficina docente';

        return {
          id: meeting.id,
          teacherName: teacher?.name ?? 'Profesor',
          teacherEmail: teacher?.email,
          location,
          dateLabel: formatLongDate(start),
          timeLabel: `${formatClock(start)} - ${formatClock(end)} (${meeting.durationMinutes} min)`,
          statusLabel:
            MEETING_STATUS_LABELS[meeting.status] ?? meeting.status.toUpperCase(),
          statusColor: MEETING_STATUS_COLORS[meeting.status] ?? 'blue',
          canCancel:
            isOwnProfile &&
            (meeting.status === 'Pending' || meeting.status === 'Confirmed'),
        };
      });
  }, [targetUser, meetingsSource, usersById, structureNames, isOwnProfile]);

  const admissionYear = useMemo(() => {
    if (!targetUser?.registeredAt) return undefined;
    const year = new Date(targetUser.registeredAt).getFullYear();
    return Number.isNaN(year) ? undefined : String(year);
  }, [targetUser]);

  const handleLogout = () => {
    logout();
    closePanel();
    navigate('/login');
  };

  const handleManageInAdmin = () => {
    if (!targetUser) return;
    const searchTarget = targetUser.email || targetUser.name;
    useUiState.getState().setAdminSearchQuery(searchTarget);
    closePanel();
    navigate('/administration');
  };

  return (
    <>
      <ModalOverlay
        isOpen={activePanel === 'userProfile' && !!targetUser}
        onClose={closePanel}
      >
        {targetUser && (
          <UserProfilePanel
            name={targetUser.name}
            role={targetUser.role}
            admissionYear={admissionYear}
            email={targetUser.email}
            photoUrl={targetUser.avatar}
            isOwnProfile={isOwnProfile}
            showAllTabs={!isOwnProfile && isAdmin}
            onClose={closePanel}
            onLogout={isOwnProfile ? handleLogout : undefined}
            onManageInAdmin={!isOwnProfile && isAdmin ? handleManageInAdmin : undefined}
            objectReports={objectReports}
            incidentReports={incidentReports}
            requestedMeetings={requestedMeetings}
            onCancelMeeting={
              isOwnProfile
                ? (meetingId) => {
                    if (cancelMeeting?.mutate) {
                      cancelMeeting.mutate(meetingId);
                    }
                    updateMeetingStatus.mutate({ id: meetingId, status: 'Cancelled' });
                  }
                : undefined
            }
            isCancellingMeeting={
              updateMeetingStatus.isPending || Boolean(cancelMeeting?.isPending)
            }
          />
        )}
      </ModalOverlay>

      <ModalOverlay isOpen={!!globalAlert} onClose={closeAlert}>
        {globalAlert && (
          <TimedActionCard
            key={globalAlert.id}
            title={globalAlert.title}
            description={globalAlert.description}
            initialDurationMs={globalAlert.initialDurationMs}
            options={globalAlert.options}
          />
        )}
      </ModalOverlay>

      {/* Floating Toast Notification for General Views */}
      {editorToast && !location.pathname.startsWith('/edition') && (
        <div className="fixed bottom-6 right-6 z-50 pointer-events-none">
          <div
            key={editorToast.id}
            className={`animate-toast-expo flex items-center px-4 py-2.5 rounded-xl text-xs font-bold shadow-2xl border backdrop-blur-md will-change-transform ${
              editorToast.type === 'error'
                ? 'bg-red-50/95 border-red-200 text-page-red'
                : editorToast.type === 'info'
                ? 'bg-blue-50/95 border-blue-200 text-page-blue'
                : 'bg-emerald-50/95 border-emerald-200 text-emerald-800'
            }`}
          >
            <span>{editorToast.message}</span>
          </div>
        </div>
      )}
    </>
  );
};
