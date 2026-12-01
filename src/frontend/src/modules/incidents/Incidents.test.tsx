import { describe, it, expect, vi, beforeEach } from 'vitest';
import { render, screen, fireEvent } from '@testing-library/react';
import { IncidentCard } from './IncidentCard';
import { PublishReportCard } from './PublishReportCard';
import { ChangeReportStatusModal } from './ChangeReportStatusModal';
import { renderWithQueryClient } from '../../test/renderWithQueryClient';
import { TicketStatus } from '../../constants/ticketStatus';
import type { ReportDto } from '../../dtos/incident/reports/ReportDto';

vi.mock('../../hooks/useCampus', () => ({
  useCampuses: () => ({
    data: [{ id: 'c1', name: 'Campus San Juan' }],
    isLoading: false,
  }),
  useStructures: () => ({
    data: [{ id: 's1', name: 'Edificio A', campusId: 'c1' }],
    isLoading: false,
  }),
  useBuildingLocations: () => ({
    data: [],
    isLoading: false,
  }),
}));

const mockUpdateStatusMutate = vi.fn();
vi.mock('../../hooks/useReports', () => ({
  useUpdateReportStatus: () => ({
    mutate: mockUpdateStatusMutate,
    isPending: false,
  }),
}));

describe('Incidents modules', () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  describe('IncidentCard', () => {
    it('renders incident card information and triggers status change', () => {
      const onStatusChangeClick = vi.fn();
      renderWithQueryClient(
        <IncidentCard
          title="Fuga de agua"
          description="Hay una fuga en el piso 2"
          campus="San Juan"
          location="Edificio A"
          status="Pendiente"
          reporterName="Pedro"
          reportTime="Hace 5m"
          onStatusChangeClick={onStatusChangeClick}
        />,
      );

      expect(screen.getByText('Fuga de agua')).toBeInTheDocument();
      expect(screen.getByText(/"Hay una fuga en el piso 2"/i)).toBeInTheDocument();

      const settingsBtn = screen.getByRole('button', { name: /ajustes del reporte/i });
      fireEvent.click(settingsBtn);

      const dialog = screen.getByRole('dialog');
      expect(dialog.parentElement).toHaveClass('fixed');
      expect(dialog.parentElement?.parentElement).toBe(document.body);

      const changeBtn = screen.getByRole('button', { name: /cambiar estado/i });
      fireEvent.click(changeBtn);
      expect(onStatusChangeClick).toHaveBeenCalled();
    });
  });

  describe('PublishReportCard', () => {
    it('fills form and publishes incident report once at least one image is attached', () => {
      const onPublish = vi.fn();
      const onDiscard = vi.fn();

      const { container } = renderWithQueryClient(
        <PublishReportCard onPublish={onPublish} onDiscard={onDiscard} />,
      );

      expect(screen.getByText('PUBLICAR REPORTE')).toBeInTheDocument();

      const titleInput = screen.getByPlaceholderText('TÍTULO DEL REPORTE');
      const descInput = screen.getByPlaceholderText('DESCRIPCIÓN DEL INCIDENTE');

      fireEvent.change(titleInput, { target: { value: 'Ventana rota' } });
      fireEvent.change(descInput, { target: { value: 'Sala 101 ventana trizada' } });

      const publishBtn = screen.getByRole('button', { name: /publicar/i });
      expect(publishBtn).toBeDisabled();

      const fileInput = container.querySelector('input[type="file"]') as HTMLInputElement;
      const sampleFile = new File(['img'], 'ventana.png', { type: 'image/png' });
      fireEvent.change(fileInput, { target: { files: [sampleFile] } });

      expect(publishBtn).not.toBeDisabled();
      fireEvent.click(publishBtn);

      expect(onPublish).toHaveBeenCalledWith({
        title: 'Ventana rota',
        description: 'Sala 101 ventana trizada',
        structureId: 's1',
        files: [sampleFile],
      });
    });
  });

  describe('ChangeReportStatusModal', () => {
    it('allows changing report status and saving', () => {
      const onClose = vi.fn();
      const mockReport: ReportDto = {
        id: 'r1',
        ticketType: TicketStatus.Pending,
        structureRefId: 's1',
        reportedAt: '2026-11-03',
        complaintDetails: {
          title: 'Gotera',
          description: 'Gotera en techo',
        },
      } as unknown as ReportDto;

      renderWithQueryClient(
        <ChangeReportStatusModal
          isOpen={true}
          onClose={onClose}
          report={mockReport}
          locationName="Edificio A"
        />,
      );

      expect(screen.getByText(/cambiar estado del reporte/i)).toBeInTheDocument();
      expect(screen.getByText(/Gotera/)).toBeInTheDocument();

      const resolvedOption = screen.getByText('RESUELTO');
      fireEvent.click(resolvedOption);

      const saveBtn = screen.getByRole('button', { name: /guardar estado/i });
      fireEvent.click(saveBtn);

      expect(mockUpdateStatusMutate).toHaveBeenCalledWith(
        expect.objectContaining({
          id: 'r1',
          status: TicketStatus.Resolved,
        }),
        expect.any(Object),
      );
    });

    it('renders nothing without a report and syncs when the report changes', () => {
      const onClose = vi.fn();
      const first: ReportDto = {
        id: 'r1',
        userRefId: 'u1',
        structureRefId: 's1',
        ticketType: TicketStatus.Pending,
        isActive: true,
        reportedAt: '2026-11-03',
        complaintDetails: { title: 'Gotera', description: 'Gotera en techo' },
        lostObjectId: null,
      };
      const { rerender } = render(
        <ChangeReportStatusModal isOpen={true} onClose={onClose} report={null} />,
      );

      expect(screen.queryByText(/cambiar estado del reporte/i)).not.toBeInTheDocument();

      rerender(
        <ChangeReportStatusModal isOpen={true} onClose={onClose} report={first} />,
      );
      expect(screen.getByText(/Gotera/)).toBeInTheDocument();

      const second: ReportDto = {
        ...first,
        id: 'r2',
        ticketType: TicketStatus.Resolved,
        complaintDetails: null,
      };
      rerender(
        <ChangeReportStatusModal isOpen={true} onClose={onClose} report={second} />,
      );
      expect(screen.getByText(/Reporte de incidente/)).toBeInTheDocument();
      expect(screen.getByRole('button', { name: /guardar estado/i })).toBeDisabled();

      rerender(
        <ChangeReportStatusModal isOpen={true} onClose={onClose} report={null} />,
      );
      expect(screen.queryByText(/cambiar estado del reporte/i)).not.toBeInTheDocument();
    });
  });
});
