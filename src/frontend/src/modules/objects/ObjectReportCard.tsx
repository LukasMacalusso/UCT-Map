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
import TicketIcon from '../../assets/svg/icons/icon_category.svg?react';
import PencilIcon from '../../assets/svg/icons/icon_pencil.svg?react';
import TrashIcon from '../../assets/svg/icons/icon_trash.svg?react';
import BriefcaseIcon from '../../assets/svg/icons/icon_briefcase.svg?react';
import SettingIcon from '../../assets/svg/icons/icon_setting.svg?react';

import type { ObjectReportAction } from '../../interfaces/ObjectReportAction';

export interface ObjectReportCardProps {
  title: string;
  status: string;
  statusColor?: 'blue' | 'green' | 'yellow' | 'red' | 'gray' | 'white';
  photoUrl?: string;
  photoUrls?: string[];
  campus?: string;
  building: string;
  code?: string;
  actions: ObjectReportAction[];
  compact?: boolean;
  className?: string;
  isArchived?: boolean;
  onStatusChangeClick?: () => void;
  onArchiveClick?: () => void;
  onDeleteClick?: () => void;
}

export const ObjectReportCard = ({
  title,
  status,
  statusColor = 'blue',
  photoUrl,
  photoUrls,
  campus,
  building,
  code,
  actions,
  compact = false,
  className = '',
  isArchived = false,
  onStatusChangeClick,
  onArchiveClick,
  onDeleteClick,
}: ObjectReportCardProps) => {
  const [isActionsOpen, setIsActionsOpen] = useState(false);

  const hasActions = Boolean(onStatusChangeClick || onArchiveClick || onDeleteClick);
  const images =
    photoUrls && photoUrls.length > 0 ? photoUrls : photoUrl ? [photoUrl] : [];

  return (
    <Panel
      color="white"
      outerClassName={`w-full ${compact ? '!w-full !max-w-full' : 'max-w-3xl min-h-[14rem]'} ${className}`}
      innerClassName={`${compact ? 'p-4 gap-4' : 'p-5 gap-5'} flex flex-row items-stretch`}
    >
      {/* Object Image */}
      {images.length > 1 ? (
        <ImageGallery
          images={images}
          width={compact ? 'w-24' : 'w-44'}
          height={compact ? 'h-24' : 'h-full min-h-[11rem]'}
          className="flex-shrink-0"
        />
      ) : (
        <PhotoFrame
          src={images[0] ?? photoUrl}
          className={`${compact ? 'w-24 h-24 rounded-xl' : 'w-44 h-full min-h-[11rem] rounded-xl'} flex-shrink-0 shadow-sm`}
        />
      )}

      {/* Right container */}
      <div className="flex flex-col flex-1 min-w-0 justify-between self-stretch">
        <div className="flex flex-col gap-1.5">
          {/* Title and state */}
          <div className="flex justify-between items-start mb-0.5">
            <h2 className={`${compact ? 'text-base' : 'text-xl'} font-bold text-gray-800 uppercase tracking-wide leading-tight line-clamp-2 mr-2`}>
              {title}
            </h2>
            <Tag
              label={status}
              color={statusColor}
              className={`${compact ? '!text-xs !px-2.5 !py-0.5' : '!text-xs !px-3 !py-1 font-semibold'} uppercase flex-shrink-0`}
            />
          </div>

          {/* User actions */}
          {!compact && (
            <div className="flex flex-col gap-1 my-0.5">
              {actions.map((action, idx) => (
                <UserActionInfo
                  key={idx}
                  title={action.title}
                  subtitle={action.subtitle}
                  avatarSrc={action.avatarSrc}
                  size="sm"
                  className="!p-0 !bg-transparent"
                  onClick={action.onClick}
                />
              ))}
            </div>
          )}

          {/* Location: Campus & Building */}
          <div className="flex flex-col gap-1">
            {campus && (
              <IconText
                icon={<BuildingIcon className={compact ? 'w-3.5 h-3.5 text-gray-500' : 'w-4 h-4 text-gray-500'} />}
                text={campus}
                className={`${compact ? '!text-xs' : '!text-sm'} font-medium text-gray-600`}
              />
            )}
            <IconText
              icon={<MapPinIcon className={compact ? 'w-3.5 h-3.5 text-gray-500' : 'w-4 h-4 text-gray-500'} />}
              text={building}
              className={`${compact ? '!text-xs' : '!text-sm'} font-medium text-gray-600`}
            />
            {code && (
              <IconText
                icon={<TicketIcon className={compact ? 'w-3.5 h-3.5 text-gray-500' : 'w-4 h-4 text-gray-500'} />}
                text={code}
                className={`${compact ? '!text-xs' : '!text-sm'} font-medium text-gray-600`}
              />
            )}
          </div>
        </div>

        {/* Bottom Action: Single Settings Button & Modal Window */}
        {hasActions && (
          <div className="pt-2 flex items-center justify-end">
            <Button
              type="button"
              variant="solid"
              color={isActionsOpen ? 'blue' : 'gray'}
              size="sm"
              onClick={() => setIsActionsOpen(true)}
              title="Ajustes del objeto"
              aria-label="Ajustes del objeto"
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
                      Ajustes del objeto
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
                      title="Cambiar estado del objeto"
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
                      title={isArchived ? 'Desarchivar objeto' : 'Archivar objeto'}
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
                      title="Eliminar objeto perdido"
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
      </div>
    </Panel>
  );
};
