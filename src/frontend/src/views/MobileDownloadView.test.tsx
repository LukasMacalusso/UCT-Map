import { describe, it, expect, afterEach } from 'vitest';
import { render, screen, fireEvent, act } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { AppRouter } from '../router/AppRouter';
import { MobileDownloadView } from './MobileDownloadView';
import { isMobileEnvironment } from '../hooks/useIsMobileDevice';
import { renderWithQueryClient } from '../test/renderWithQueryClient';

describe('MobileDownloadView & Mobile Device Detection', () => {
  const originalInnerWidth = window.innerWidth;
  const originalUserAgent = navigator.userAgent;

  afterEach(() => {
    Object.defineProperty(window, 'innerWidth', {
      writable: true,
      configurable: true,
      value: originalInnerWidth,
    });
    Object.defineProperty(navigator, 'userAgent', {
      writable: true,
      configurable: true,
      value: originalUserAgent,
    });
  });

  it('detects mobile user agents and small viewports in isMobileEnvironment', () => {
    expect(isMobileEnvironment('Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)', 1280)).toBe(true);
    expect(isMobileEnvironment('Mozilla/5.0 (Linux; Android 14; Pixel 8)', 1280)).toBe(true);
    expect(isMobileEnvironment('Mozilla/5.0 (X11; Linux x86_64)', 390)).toBe(true);
    expect(isMobileEnvironment('Mozilla/5.0 (X11; Linux x86_64)', 1024)).toBe(false);
  });

  it('renders MobileDownloadView without location caption and shows feedback when the fake download button is clicked', () => {
    render(<MobileDownloadView />);

    expect(
      screen.getByRole('heading', { name: /en la comodidad de tu bolsillo/i }),
    ).toBeInTheDocument();
    expect(screen.queryByText('Campus San Francisco')).not.toBeInTheDocument();

    const downloadButton = screen.getByRole('button', {
      name: /descargar app móvil/i,
    });
    expect(downloadButton).toBeInTheDocument();
    expect(screen.queryByRole('status')).not.toBeInTheDocument();

    fireEvent.click(downloadButton);

    expect(screen.getByRole('status')).toHaveTextContent(
      /estará disponible para descarga directa muy pronto/i,
    );
  });

  it('redirects the whole AppRouter to MobileDownloadView when on a mobile viewport', () => {
    Object.defineProperty(window, 'innerWidth', {
      writable: true,
      configurable: true,
      value: 375,
    });

    renderWithQueryClient(
      <MemoryRouter initialEntries={['/login']}>
        <AppRouter />
      </MemoryRouter>,
    );

    expect(
      screen.getByRole('heading', { name: /en la comodidad de tu bolsillo/i }),
    ).toBeInTheDocument();

    act(() => {
      Object.defineProperty(window, 'innerWidth', {
        writable: true,
        configurable: true,
        value: 1280,
      });
      window.dispatchEvent(new Event('resize'));
    });

    expect(
      screen.queryByRole('heading', { name: /en la comodidad de tu bolsillo/i }),
    ).not.toBeInTheDocument();
  });
});
