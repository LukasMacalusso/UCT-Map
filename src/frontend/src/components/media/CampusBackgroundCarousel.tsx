import { useState, useEffect } from 'react';
import LocationIcon from '../../assets/svg/icons/icon_location.svg?react';

import bg1 from '../../assets/images/uct_login_image_1.jpg';
import bg2 from '../../assets/images/uct_login_image_2.jpg';
import bg3 from '../../assets/images/uct_login_image_3.jpg';
import bg4 from '../../assets/images/uct_login_image_4.jpg';
import bg5 from '../../assets/images/uct_login_image_5.jpg';
import bg6 from '../../assets/images/uct_login_image_6.jpg';
import bg7 from '../../assets/images/uct_login_image_7.jpg';
import bg8 from '../../assets/images/uct_login_image_8.jpg';
import bg9 from '../../assets/images/uct_login_image_9.jpg';
import type { LoginBackgroundData } from '../../interfaces/LoginBackgroundData';

const backgroundData: LoginBackgroundData[] = [
  { img: bg1, campus: 'Campus San Francisco', location: 'Edificio Central' },
  { img: bg2, campus: 'Campus Monseñor Alejandro Menchaca Lira', location: 'Casona Malmus' },
  { img: bg3, campus: 'Campus Monseñor Alejandro Menchaca Lira', location: 'Sala de Estudio' },
  { img: bg4, campus: 'Campus Monseñor Alejandro Menchaca Lira', location: 'Entrada' },
  { img: bg5, campus: 'Campus San Juan Pablo II', location: 'Laguna' },
  { img: bg6, campus: 'Campus San Juan Pablo II', location: 'Auditorio' },
  { img: bg7, campus: 'Campus Doctor Luis Rivas del Canto', location: 'Veterinaria' },
  { img: bg8, campus: 'Campus Nuestra Señora de Lourdes', location: 'Sala Principal' },
  { img: bg9, campus: 'Campus San Juan Pablo II', location: 'Edificio 8' },
];

export interface CampusBackgroundCarouselProps {
  showLocationInfo?: boolean;
}

export const CampusBackgroundCarousel = ({
  showLocationInfo = true,
}: CampusBackgroundCarouselProps) => {
  const [currentIndex, setCurrentIndex] = useState<number>(() =>
    backgroundData.length > 0 ? Math.floor(Math.random() * backgroundData.length) : 0,
  );

  useEffect(() => {
    if (backgroundData.length === 0) return;

    const intervalId = setInterval(() => {
      setCurrentIndex((prev) => (prev + 1) % backgroundData.length);
    }, 6000);

    return () => clearInterval(intervalId);
  }, []);

  return (
    <>
      {backgroundData.map((data, index) => {
        const isCurrent = index === currentIndex;
        const isPrevious =
          index === (currentIndex - 1 + backgroundData.length) % backgroundData.length;

        let positionClass = 'opacity-0 translate-x-16';
        if (isCurrent) {
          positionClass = 'opacity-100 translate-x-0';
        } else if (isPrevious) {
          positionClass = 'opacity-0 -translate-x-16';
        }

        return (
          <div
            key={data.img}
            className={`absolute inset-0 transition-all duration-[1500ms] ease-in-out z-0 overflow-hidden ${positionClass}`}
          >
            <div
              className="absolute inset-0 w-full h-full bg-cover bg-center"
              style={{ backgroundImage: `url(${data.img})` }}
            />
          </div>
        );
      })}

      <div className="absolute inset-0 bg-black/40 z-0 pointer-events-none" />

      {showLocationInfo &&
        backgroundData.map((data, index) => {
          const isCurrent = index === currentIndex;
          return (
            <div
              key={`${data.img}-info`}
              className={`absolute top-6 right-6 md:top-8 md:right-8 flex items-center gap-3 z-20 transition-opacity duration-[1500ms] ease-in-out ${
                isCurrent ? 'opacity-100' : 'opacity-0 pointer-events-none'
              }`}
            >
              <div className="flex flex-col items-end text-right">
                <span className="text-base sm:text-lg font-bold text-white tracking-wide drop-shadow-md">
                  {data.campus}
                </span>
                <span className="text-xs sm:text-sm font-medium text-white/80 drop-shadow-md">
                  {data.location}
                </span>
              </div>
              <LocationIcon className="w-7 h-7 sm:w-8 sm:h-8 text-white" />
            </div>
          );
        })}
    </>
  );
};
