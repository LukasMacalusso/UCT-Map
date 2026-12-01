import { useState } from 'react';
import { Panel } from '../../components/layout/Panel';
import { ModalOverlay } from '../../components/layout/ModalOverlay';
import { PhotoFrame } from '../../components/media/PhotoFrame';
import { ImageGallery } from '../../components/media/ImageGallery';
import { UserActionInfo } from '../../components/ui/UserActionInfo';
import { IconText } from '../../components/ui/IconText';
import { Tag } from '../../components/ui/Tag';
import { Button } from '../../components/ui/Button';
import { CloseButton } from '../../components/ui/ExitButton';
import MapPinIcon from '../../assets/svg/icons/icon_location.svg?react';
import BuildingIcon from '../../assets/svg/icons/icon_building.svg?react';
import PencilIcon from '../../assets/svg/icons/icon_pencil.svg?react';
import TrashIcon from '../../assets/svg/icons/icon_trash.svg?react';
import BriefcaseIcon from '../../assets/svg/icons/icon_briefcase.svg?react';
import SettingIcon from '../../assets/svg/icons/icon_setting.svg?react';

export interface IncidentCardProps {
  campus?: string;
  location: string;
  status: string;
  statusColor?: 'blue' | 'green' | 'yellow' | 'red' | 'gray' | 'white';
  photoUrl?: string;
  photoUrls?: string[];
  title: string;
  reporterName: string;
  reportTime: string;
  reporterAvatar?: string;
  description: string;
  compact?: boolean;
  className?: string;
  isArchived?: boolean;
  onReporterClick?: () => void;
  onStatusChangeClick?: () => void;
  onArchiveClick?: () => void;
  onDeleteClick?: () => void;
}

export const IncidentCard = ({
  campus,
  location,
  status,
  statusColor = 'red',
  photoUrl,
  photoUrls,
  title,
  reporterName,
  reportTime,
  reporterAvatar,
  description,
  compact = false,
  className = '',
  isArchived = false,
  onReporterClick,
  onStatusChangeClick,
  onArchiveClick,
  onDeleteClick,
}: IncidentCardProps) => {
  const [isActionsOpen, setIsActionsOpen] = useState(false);

  const hasActions = Boolean(onStatusChangeClick || onArchiveClick || onDeleteClick);
  const images =
    photoUrls && photoUrls.length > 0 ? photoUrls : photoUrl ? [photoUrl] : [];

  return (
    <Panel
      color="white"
      outerClassName={`w-full ${compact ? '!w-full !max-w-full' : 'max-w-2xl min-h-[35rem]'} flex flex-col justify-between ${className}`}
      innerClassName={`${compact ? 'p-3 gap-2.5' : 'p-5 gap-3.5'} flex flex-col h-full justify-between flex-1`}
    >
      <div className="flex flex-col gap-2.5">
        {/* Location (Campus & Building) and state */}
        <div className="flex justify-between items-start gap-2 mb-1">
          <div className="flex flex-col gap-1 min-w-0">
            {campus && (
              <IconText
                icon={<BuildingIcon className={compact ? 'w-3.5 h-3.5 text-gray-500' : 'w-4 h-4 text-gray-500'} />}
                text={campus}
                className={`${compact ? '!text-xs' : '!text-sm'} font-medium text-gray-600`}
              />
            )}
            <IconText
              icon={<MapPinIcon className={compact ? 'w-3.5 h-3.5 text-gray-500' : 'w-4 h-4 text-gray-500'} />}
              text={location}
              className={`${compact ? '!text-xs' : '!text-sm'} font-medium text-gray-600`}
            />
          </div>
          <Tag
            label={status}
            color={statusColor}
            className={`${compact ? '!text-xs !px-2.5 !py-0.5' : '!text-xs !px-3 !py-1 font-semibold'} uppercase flex-shrink-0`}
          />
        </div>

        {/* Incident image */}
        {images.length > 1 ? (
          <ImageGallery
            images={images}
            width="w-full"
            height={compact ? 'h-28' : 'h-52'}
            className="mb-1"
          />
        ) : (
          <PhotoFrame
            src={images[0] ?? photoUrl}
            className={`w-full ${compact ? 'h-28 rounded-xl' : 'h-52 rounded-xl'} object-cover mb-1 shadow-sm`}
          />
        )}

        {/* Incident name */}
        <h2 className={`${compact ? 'text-base' : 'text-xl'} font-bold text-gray-800 uppercase tracking-wide leading-tight line-clamp-2`}>
          {title}
        </h2>

        {/* Report Information */}
        {!compact && (
          <UserActionInfo
            title={`Reportado por ${reporterName}`}
            subtitle={reportTime}
            avatarSrc={reporterAvatar}
            size="sm"
            className="!p-0 !bg-transparent"
            onClick={onReporterClick}
          />
        )}

        {/* Description */}
        <p className={`${compact ? 'text-xs' : 'text-sm'} text-gray-600 leading-relaxed line-clamp-3 break-words`}>
          "{description}"
        </p>
      </div>

      {/* Bottom Action: Single Settings Button & Modal Window */}
      {hasActions && (
        <div className="mt-3 pt-2.5 border-t border-gray-100 flex items-center justify-end">
          <Button
            type="button"
            variant="solid"
            color={isActionsOpen ? 'blue' : 'gray'}
            size="sm"
            onClick={() => setIsActionsOpen(true)}
            title="Ajustes del reporte"
            aria-label="Ajustes del reporte"
            className="!w-10 !h-10 !p-0 flex items-center justify-center"
          >
            <SettingIcon className="w-5 h-5" />
          </Button>

          <ModalOverlay isOpen={isActionsOpen} onClose={() => setIsActionsOpen(false)}>
            <Panel
              withUctBorder={true}
              color="white"
              size="sm"
              outerClassName="!w-[22rem] max-w-[90vw] shadow-2xl"
              innerClassName="p-6 flex flex-col gap-4"
            >
              <div className="flex items-start justify-between gap-2 pb-2 border-b border-gray-100">
                <div className="flex flex-col min-w-0">
                  <h3 className="text-lg font-bold text-gray-800 uppercase tracking-tight">
                    Ajustes del reporte
                  </h3>
                  <span className="text-xs font-medium text-gray-500 truncate">{title}</span>
                </div>
                <CloseButton
                  variant="ghost"
                  size="md"
                  onClick={() => setIsActionsOpen(false)}
                />
              </div>

              <div className="flex flex-col gap-2.5">
                {onStatusChangeClick && (
                  <Button
                    type="button"
                    variant="solid"
                    color="blue"
                    size="md"
                    onClick={() => {
                      setIsActionsOpen(false);
                      onStatusChangeClick();
                    }}
                    title="Cambiar estado del reporte"
                    className="!w-full flex items-center justify-center gap-2"
                  >
                    <PencilIcon className="w-4 h-4" />
                    <span>Cambiar estado</span>
                  </Button>
                )}

                {onArchiveClick && (
                  <Button
                    type="button"
                    variant="solid"
                    color="yellow"
                    size="md"
                    onClick={() => {
                      setIsActionsOpen(false);
                      onArchiveClick();
                    }}
                    title={isArchived ? 'Desarchivar reporte' : 'Archivar reporte'}
                    className="!w-full flex items-center justify-center gap-2"
                  >
                    <BriefcaseIcon className="w-4 h-4" />
                    <span>{isArchived ? 'Desarchivar' : 'Archivar'}</span>
                  </Button>
                )}

                {onDeleteClick && (
                  <Button
                    type="button"
                    variant="solid"
                    color="red"
                    size="md"
                    onClick={() => {
                      setIsActionsOpen(false);
                      onDeleteClick();
                    }}
                    title="Eliminar reporte"
                    className="!w-full flex items-center justify-center gap-2"
                  >
                    <TrashIcon className="w-4 h-4" />
                    <span>Eliminar</span>
                  </Button>
                )}
              </div>
            </Panel>
          </ModalOverlay>
        </div>
      )}
    </Panel>
  );
};
