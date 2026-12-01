import { describe, it, expect, vi, beforeEach } from 'vitest';
import { incidentService } from './incidentService';
import httpClient from '../api/httpClient';
import { TicketStatus } from '../constants/ticketStatus';
import { LostObjectStatus } from '../constants/lostObjectsStatus';

vi.mock('../api/httpClient');

describe('incidentService', () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  describe('reports', () => {
    it('searchReports calls GET /api/incident/reports', async () => {
      vi.mocked(httpClient.get).mockResolvedValueOnce({ data: { items: [], totalPages: 1 } });
      const res = await incidentService.searchReports({ page: 1 });
      expect(res.totalPages).toBe(1);
    });

    it('getReport calls GET /api/incident/reports/:id', async () => {
      vi.mocked(httpClient.get).mockResolvedValueOnce({ data: { id: 'r1' } });
      const res = await incidentService.getReport('r1');
      expect(res.id).toBe('r1');
    });

    it('createReport calls POST /api/incident/reports', async () => {
      vi.mocked(httpClient.post).mockResolvedValueOnce({ data: { id: 'new-r1' } });
      const res = await incidentService.createReport({
        structureRefId: 'st-1',
        isActive: true,
        reportedAt: '2026-11-29T00:00:00Z',
        ticketType: TicketStatus.Pending,
      });
      expect(res).toBe('new-r1');
    });

    it('createReport sends multipart FormData when files are provided', async () => {
      vi.mocked(httpClient.post).mockResolvedValueOnce({ data: { id: 'new-r-multipart' } });
      const file = new File(['dummy'], 'photo.png', { type: 'image/png' });
      const res = await incidentService.createReport(
        {
          structureRefId: 'st-1',
          isActive: true,
          reportedAt: '2026-11-29T00:00:00Z',
          ticketType: TicketStatus.Pending,
        },
        [file],
      );
      expect(res).toBe('new-r-multipart');
      expect(httpClient.post).toHaveBeenCalledWith(
        '/api/incident/reports',
        expect.any(FormData),
      );
    });

    it('updateReportStatus, archiveReport and deleteReport', async () => {
      vi.mocked(httpClient.patch).mockResolvedValueOnce({ data: {} });
      await incidentService.updateReportStatus('r1', TicketStatus.Resolved);
      expect(httpClient.patch).toHaveBeenCalledWith('/api/incident/reports/r1/report/status', {
        status: TicketStatus.Resolved,
        complainStatus: undefined,
      });

      vi.mocked(httpClient.patch).mockResolvedValueOnce({ data: {} });
      await incidentService.archiveReport('r1', false);
      expect(httpClient.patch).toHaveBeenCalledWith('/api/incident/reports/r1/archive', {
        isActive: false,
      });

      vi.mocked(httpClient.delete).mockResolvedValueOnce({ data: {} });
      await incidentService.deleteReport('r1');
      expect(httpClient.delete).toHaveBeenCalledWith('/api/incident/reports/r1');
    });
  });

  describe('lost objects', () => {
    it('searchLostObjects maps items directly including userRefId from LostObjectResponse', async () => {
      vi.mocked(httpClient.get).mockResolvedValueOnce({
        data: {
          items: [
            {
              lostObjectId: 'lo1',
              userRefId: 'author-123',
              title: 'Lost watch',
              status: 'Pending',
              date: '2026-11-03',
              structureId: 'st-1',
            },
          ],
          totalPages: 1,
        },
      });

      const res = await incidentService.searchLostObjects();
      expect(res.items.length).toBe(1);
      expect(res.items[0].userRefId).toBe('author-123');
      expect(httpClient.get).toHaveBeenCalledTimes(1);
    });

    it('getLostObject fetches object and maps userRefId directly', async () => {
      vi.mocked(httpClient.get).mockResolvedValueOnce({
        data: { lostObjectId: 'lo1', title: 'Lost item', userRefId: 'user-99', status: 'Pending' },
      });

      const res = await incidentService.getLostObject('lo1');
      expect(res.id).toBe('lo1');
      expect(res.userRefId).toBe('user-99');
      expect(httpClient.get).toHaveBeenCalledTimes(1);
    });

    it('createLostObject calls POST /api/incident/lost-objects directly without extra ticket workaround', async () => {
      vi.mocked(httpClient.post).mockResolvedValueOnce({ data: { id: 'lo-created' } });

      const res = await incidentService.createLostObject({
        title: 'Keys',
        description: 'Car keys',
        status: LostObjectStatus.Pending,
        structureId: 'st-1',
      });
      expect(res).toBe('lo-created');
      expect(httpClient.post).toHaveBeenCalledTimes(1);
    });

    it('createLostObject sends multipart FormData when files are provided', async () => {
      vi.mocked(httpClient.post).mockResolvedValueOnce({ data: { id: 'lo-multipart' } });
      const file = new File(['dummy'], 'keys.jpg', { type: 'image/jpeg' });

      const res = await incidentService.createLostObject(
        {
          title: 'Keys',
          description: 'Car keys',
          status: LostObjectStatus.Pending,
          structureId: 'st-1',
        },
        [file],
      );
      expect(res).toBe('lo-multipart');
      expect(httpClient.post).toHaveBeenCalledWith(
        '/api/incident/lost-objects',
        expect.any(FormData),
      );
    });

    it('updateLostObjectStatus and deleteLostObject', async () => {
      vi.mocked(httpClient.patch).mockResolvedValueOnce({ data: {} });
      await incidentService.updateLostObjectStatus('lo1', LostObjectStatus.Resolved);
      expect(httpClient.patch).toHaveBeenCalledWith('/api/incident/lost-objects/lo1/lost/status', {
        status: LostObjectStatus.Resolved,
      });

      vi.mocked(httpClient.delete).mockResolvedValueOnce({ data: {} });
      await incidentService.deleteLostObject('lo1');
      expect(httpClient.delete).toHaveBeenCalledWith('/api/incident/lost-objects/lo1');
    });
  });
});
