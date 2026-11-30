import { describe, it, expect, vi, beforeEach } from 'vitest';
import { render, screen, fireEvent } from '@testing-library/react';
import { ObjectReportCard } from './ObjectReportCard';
import { ReportLostObjectCard } from './ReportLostObjectCard';
import { PublishReportCard } from './PublishReportCard';
import { ChangeObjectStatusModal } from './ChangeObjectStatusModal';
import { renderWithQueryClient } from '../../test/renderWithQueryClient';
import { LostObjectStatus } from '../../constants/lostObjectsStatus';
import type { LostObjectDto } from '../../dtos/incident/objects/LostObjectDto';

vi.mock('../../hooks/useCampus', () => ({
  useCampuses: () => ({
    data: [{ id: 'c1', name: 'Campus San Juan' }],
    isLoading: false,
  }),
  useStructures: () => ({
    data: [{ id: 's1', name: 'Biblioteca', campusId: 'c1' }],
    isLoading: false,
  }),
  useBuildingLocations: () => ({
    data: [{ id: 'b1', name: 'Edificio A', metadata: { campusId: 'c1' } }],
    isLoading: false,
  }),
}));

const mockUpdateLostObjectStatus = vi.fn();
vi.mock('../../hooks/useLostObjects', () => ({
  useUpdateLostObjectStatus: () => ({
    mutate: mockUpdateLostObjectStatus,
    isPending: false,
  }),
}));

describe('Objects modules', () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  describe('ObjectReportCard', () => {
    it('renders object details and triggers status click', () => {
      const onStatusChangeClick = vi.fn();
      renderWithQueryClient(
        <ObjectReportCard
          title="Notebook Dell"
          building="Biblioteca"
          campus="San Juan"
          status="Pendiente"
          actions={[
            {
              actorRole: 'Student',
              actorName: 'Camila',
              actionText: 'Reportado',
              actionDate: 'Hace 1h',
            },
          ]}
          onStatusChangeClick={onStatusChangeClick}
        />,
      );

      expect(screen.getByText('Notebook Dell')).toBeInTheDocument();
      expect(screen.getByText('Biblioteca')).toBeInTheDocument();

      const settingsBtn = screen.getByRole('button', { name: /ajustes del objeto/i });
      fireEvent.click(settingsBtn);

      const dialog = screen.getByRole('dialog');
      expect(dialog.parentElement).toHaveClass('fixed');
      expect(dialog.parentElement?.parentElement).toBe(document.body);

      const changeBtn = screen.getByRole('button', { name: /cambiar estado/i });
      fireEvent.click(changeBtn);
      expect(onStatusChangeClick).toHaveBeenCalled();
    });
  });

  describe('ReportLostObjectCard', () => {
    it('submits lost object report once at least one image is attached', () => {
      const onPublish = vi.fn();
      const { container } = renderWithQueryClient(
        <ReportLostObjectCard onPublish={onPublish} onDiscard={vi.fn()} />,
      );

      expect(screen.getByText('REPORTAR OBJETO PERDIDO')).toBeInTheDocument();

      const titleInput = screen.getByPlaceholderText('¿QUÉ SE PERDIÓ?');
      fireEvent.change(titleInput, { target: { value: 'Billetera' } });

      const publishBtn = screen.getByRole('button', { name: /reportar perdido/i });
      expect(publishBtn).toBeDisabled();

      const fileInput = container.querySelector('input[type="file"]') as HTMLInputElement;
      const sampleFile = new File(['img'], 'billetera.png', { type: 'image/png' });
      fireEvent.change(fileInput, { target: { files: [sampleFile] } });

      expect(publishBtn).not.toBeDisabled();
      fireEvent.click(publishBtn);

      expect(onPublish).toHaveBeenCalledWith({
        title: 'Billetera',
        description: '',
        structureId: 'b1',
        files: [sampleFile],
      });
    });
  });

  describe('PublishReportCard', () => {
    it('submits object report once at least one image is attached', () => {
      const onPublish = vi.fn();
      const { container } = renderWithQueryClient(
        <PublishReportCard onPublish={onPublish} onDiscard={vi.fn()} />,
      );

      const titleInput = screen.getByPlaceholderText('TITULO');
      const descInput = screen.getByPlaceholderText('DESCRIPCIÓN');

      fireEvent.change(titleInput, { target: { value: 'Celular' } });
      fireEvent.change(descInput, { target: { value: 'Funda negra' } });

      const publishBtn = screen.getByRole('button', { name: /publicar/i });
      expect(publishBtn).toBeDisabled();

      const fileInput = container.querySelector('input[type="file"]') as HTMLInputElement;
      const sampleFile = new File(['img'], 'celular.png', { type: 'image/png' });
      fireEvent.change(fileInput, { target: { files: [sampleFile] } });

      expect(publishBtn).not.toBeDisabled();
      fireEvent.click(publishBtn);

      expect(onPublish).toHaveBeenCalledWith({
        title: 'Celular',
        description: 'Funda negra',
        structureId: 's1',
        files: [sampleFile],
      });
    });
  });

  describe('ChangeObjectStatusModal', () => {
    it('saves updated status', () => {
      const onClose = vi.fn();
      const mockObject: LostObjectDto = {
        id: 'lo1',
        lostObjectId: 'lo1',
        title: 'Billetera',
        status: LostObjectStatus.Pending,
        structureId: 's1',
        createdAt: '2026-11-03',
      };

      renderWithQueryClient(
        <ChangeObjectStatusModal isOpen={true} onClose={onClose} lostObject={mockObject} />,
      );

      expect(screen.getByText(/cambiar estado del objeto/i)).toBeInTheDocument();

      const resolvedOption = screen.getByText('RESUELTO');
      fireEvent.click(resolvedOption);

      const saveBtn = screen.getByRole('button', { name: /guardar estado/i });
      fireEvent.click(saveBtn);

      expect(mockUpdateLostObjectStatus).toHaveBeenCalledWith(
        { id: 'lo1', status: LostObjectStatus.Resolved },
        expect.any(Object),
      );
    });

    it('renders nothing without an object and syncs when the object changes', () => {
      const onClose = vi.fn();
      const first: LostObjectDto = {
        id: 'lo1',
        lostObjectId: 'lo1',
        title: 'Billetera',
        description: 'Billetera negra',
        reportedAt: '2026-11-03',
        status: LostObjectStatus.Pending,
        structureId: 's1',
      };
      const { rerender } = render(
        <ChangeObjectStatusModal isOpen={true} onClose={onClose} lostObject={null} />,
      );

      expect(screen.queryByText(/cambiar estado del objeto/i)).not.toBeInTheDocument();

      rerender(
        <ChangeObjectStatusModal isOpen={true} onClose={onClose} lostObject={first} />,
      );
      expect(screen.getByText('Billetera')).toBeInTheDocument();

      const second: LostObjectDto = {
        ...first,
        id: 'lo2',
        lostObjectId: 'lo2',
        title: 'Mochila',
        status: LostObjectStatus.Resolved,
      };
      rerender(
        <ChangeObjectStatusModal isOpen={true} onClose={onClose} lostObject={second} />,
      );
      expect(screen.getByText('Mochila')).toBeInTheDocument();
      expect(screen.getByRole('button', { name: /guardar estado/i })).toBeDisabled();

      rerender(
        <ChangeObjectStatusModal isOpen={true} onClose={onClose} lostObject={null} />,
      );
      expect(screen.queryByText(/cambiar estado del objeto/i)).not.toBeInTheDocument();
    });

    it('uses lostObjectId as fallback and ignores saves without any id', () => {
      const onClose = vi.fn();
      const fallback: LostObjectDto = {
        lostObjectId: 'fallback-id',
        title: 'Paraguas',
        description: 'Paraguas azul',
        reportedAt: '2026-11-03',
        status: LostObjectStatus.Pending,
        structureId: 's1',
      };
      const { rerender } = render(
        <ChangeObjectStatusModal isOpen={true} onClose={onClose} lostObject={fallback} />,
      );

      fireEvent.click(screen.getByText('RESUELTO'));
      fireEvent.click(screen.getByRole('button', { name: /guardar estado/i }));

      expect(mockUpdateLostObjectStatus).toHaveBeenCalledWith(
        { id: 'fallback-id', status: LostObjectStatus.Resolved },
        expect.anything(),
      );

      mockUpdateLostObjectStatus.mockClear();

      rerender(
        <ChangeObjectStatusModal
          isOpen={true}
          onClose={onClose}
          lostObject={{ ...fallback, lostObjectId: undefined }}
        />,
      );

      fireEvent.click(screen.getByText('RESUELTO'));
      fireEvent.click(screen.getByRole('button', { name: /guardar estado/i }));

      expect(mockUpdateLostObjectStatus).not.toHaveBeenCalled();
    });
  });
});
