import { useState } from 'react';
import logoUrl from '../assets/svg/logo.svg';
import mobilePhoneUrl from '../assets/images/mobile_phone.png';
import { Button } from '../components/ui/Button';
import { CampusBackgroundCarousel } from '../components/media/CampusBackgroundCarousel';

export const MobileDownloadView = () => {
  const [downloadTriggered, setDownloadTriggered] = useState(false);

  return (
    <div className="w-full min-h-screen bg-page-dark flex items-center justify-center p-5 font-sans relative overflow-hidden">
      <CampusBackgroundCarousel showLocationInfo={false} />

      <div className="w-full max-w-md bg-gradient-to-b from-page-blue from-50% to-page-yellow to-50% p-1 rounded-xl shadow-2xl relative z-10 flex flex-col">
        <div className="w-full bg-white rounded-[9px] p-6 sm:p-8 flex flex-col items-center text-center gap-4">
          {/* Header Logo */}
          <div className="flex items-center justify-center">
            <img
              src={logoUrl}
              alt="UCT Logo"
              className="w-16 h-16 object-contain"
            />
            <div className="ml-3 flex flex-col justify-center text-left font-logo">
              <span className="text-gray-800 font-black text-3xl leading-none tracking-wide block">
                UCT
              </span>
              <span className="text-gray-800 font-black text-3xl leading-none tracking-wide block">
                MAP
              </span>
            </div>
          </div>

          {/* Title & Description */}
          <div className="flex flex-col gap-2">
            <h1 className="text-2xl font-bold text-gray-800 uppercase tracking-tight leading-tight">
              En la comodidad de tu bolsillo
            </h1>
            <p className="text-sm text-gray-600 font-medium leading-relaxed">
              Para probar la experiencia móvil necesitas descargar la aplicación de UCT Map en tu teléfono.
            </p>
          </div>

          {/* Phone Mockup */}
          <div className="w-full flex justify-center -my-8">
            <img
              src={mobilePhoneUrl}
              alt="Vista previa de UCT Map en móvil"
              className="h-[320px] sm:h-[360px] w-auto object-contain drop-shadow-md"
            />
          </div>

          {/* Features Highlights */}
          <div className="w-full px-2 flex flex-col gap-2.5 text-left">
            <div className="flex items-center gap-2.5 text-xs font-bold text-gray-700">
              <span className="w-2 h-2 rounded-full bg-page-blue shrink-0" />
              <span>Rutas peatonales y geolocalización en el campus</span>
            </div>
            <div className="flex items-center gap-2.5 text-xs font-bold text-gray-700">
              <span className="w-2 h-2 rounded-full bg-page-blue shrink-0" />
              <span>Búsqueda rápida de salas, edificios y servicios</span>
            </div>
            <div className="flex items-center gap-2.5 text-xs font-bold text-gray-700">
              <span className="w-2 h-2 rounded-full bg-page-blue shrink-0" />
              <span>Reporte de incidencias y objetos perdidos al instante</span>
            </div>
          </div>

          {/* Fake Download CTA Button */}
          <div className="w-full flex flex-col gap-2.5 pt-1">
            <Button
              type="button"
              variant="solid"
              color="blue"
              size="md"
              className="w-full font-extrabold uppercase tracking-wide py-3.5 flex items-center justify-center gap-2 shadow-md"
              onClick={() => setDownloadTriggered(true)}
            >
              <svg
                className="w-5 h-5"
                fill="none"
                stroke="currentColor"
                strokeWidth="2.2"
                viewBox="0 0 24 24"
                aria-hidden="true"
              >
                <path
                  strokeLinecap="round"
                  strokeLinejoin="round"
                  d="M12 4v11m0 0l-4-4m4 4l4-4M4 19h16"
                />
              </svg>
              <span>Descargar App Móvil</span>
            </Button>

            {downloadTriggered && (
              <div
                role="status"
                className="rounded-xl bg-blue-50 border border-blue-200 px-3.5 py-2.5 text-xs font-bold text-page-blue animate-in fade-in"
              >
                El instalador de UCT Map Mobile estará disponible para descarga directa muy pronto.
              </div>
            )}
          </div>

          <span className="text-[11px] text-gray-400 font-semibold">
            Para acceder al panel web completo, ingresa desde un computador de escritorio.
          </span>
        </div>
      </div>
    </div>
  );
};
