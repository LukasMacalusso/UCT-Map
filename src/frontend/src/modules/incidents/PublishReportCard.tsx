import { useState } from 'react';
import { Panel } from '../../components/layout/Panel';
import { Input } from '../../components/ui/Input';
import { Select } from '../../components/ui/Select';
import { FileUpload } from '../../components/ui/FileUpload';
import { Button } from '../../components/ui/Button';
import { CloseButton } from '../../components/ui/ExitButton';
import BuildingIcon from '../../assets/svg/icons/icon_building.svg?react';
import { useCampuses, useStructures, useBuildingLocations } from '../../hooks/useCampus';

export interface PublishIncidentReportData {
  title: string;
  description: string;
  structureId: string;
  files: File[];
}

interface PublishReportCardProps {
  isSubmitting?: boolean;
  error?: string | null;
  onPublish?: (data: PublishIncidentReportData) => void;
  onDiscard?: () => void;
  initialCampusId?: string;
  initialStructureName?: string;
}

export const PublishReportCard = ({
  isSubmitting = false,
  error,
  onPublish,
  onDiscard,
  initialCampusId,
  initialStructureName,
}: PublishReportCardProps) => {
  const [title, setTitle] = useState('');
  const [description, setDescription] = useState('');
  const [campusSelection, setCampusSelection] = useState(initialCampusId ?? '');
  const [structureSelection, setStructureSelection] = useState('');
  const [isInitialStructureActive, setIsInitialStructureActive] = useState(true);
  const [files, setFiles] = useState<File[]>([]);

  const { data: campuses = [] } = useCampuses();
  const campusId = campusSelection || campuses[0]?.id || '';

  const { data: structures = [] } = useStructures(campusId || undefined, !!campusId);
  const { data: buildings = [] } = useBuildingLocations(campusId || undefined, !!campusId);

  const allLocations = [
    ...buildings.map((b) => ({ id: b.id, name: b.name, isBuilding: true })),
    ...structures.map((s) => ({ id: s.id, name: s.name, isBuilding: false })),
  ];

  const initialLocation = initialStructureName
    ? allLocations.find((loc) => loc.name === initialStructureName)
    : undefined;
  const structureId =
    (isInitialStructureActive ? initialLocation?.id : undefined) ||
    structureSelection ||
    allLocations[0]?.id ||
    '';

  const handleCampusChange = (value: string) => {
    setCampusSelection(value);
    setStructureSelection('');
    setIsInitialStructureActive(false);
  };

  const handleStructureChange = (value: string) => {
    setIsInitialStructureActive(false);
    setStructureSelection(value);
  };

  const campusOptions = campuses.map((campus) => ({ value: campus.id, label: campus.name }));
  const structureOptions = allLocations.map((loc) => ({
    value: loc.id,
    label: loc.name,
  }));

  const canPublish =
    title.trim() !== '' &&
    description.trim() !== '' &&
    structureId !== '' &&
    files.length > 0 &&
    !isSubmitting;

  const handlePublish = () => {
    if (!canPublish || !onPublish) return;

    onPublish({
      title: title.trim(),
      description: description.trim(),
      structureId,
      files,
    });
  };

  return (
    <Panel withUctBorder color="white" outerClassName="rounded-xl max-w-2xl w-full" innerClassName="p-8 flex flex-col gap-5">
      <div className="flex items-center justify-between w-full">
        <h2 className="text-3xl font-black text-gray-800 tracking-tight">PUBLICAR REPORTE</h2>
        <CloseButton variant="ghost" size="lg" onClick={onDiscard} />
      </div>

      <Input
        labelColor="text-gray-700"
        placeholder="TÍTULO DEL REPORTE"
        value={title}
        onChange={(e) => setTitle(e.target.value)}
      />

      <Input
        labelColor="text-gray-700"
        multiline
        placeholder="DESCRIPCIÓN DEL INCIDENTE"
        rows={3}
        value={description}
        onChange={(e) => setDescription(e.target.value)}
      />

      <div className="flex flex-col gap-1.5">
        <FileUpload
          maxFiles={3}
          label="ARRASTRA IMÁGENES AQUÍ"
          height="h-52"
          onFilesChange={setFiles}
        />
        {files.length === 0 && (
          <span className="text-xs font-medium text-gray-500">
            * Debes adjuntar al menos 1 imagen para publicar el reporte.
          </span>
        )}
      </div>

      <div className="flex flex-wrap sm:flex-nowrap gap-4 w-full">
        <div className="w-full sm:w-1/2 sm:flex-1 min-w-0">
          <Select
            labelColor="text-gray-700"
            options={campusOptions}
            value={campusId}
            onChange={handleCampusChange}
            icon={<BuildingIcon className="w-5 h-5 text-gray-700" />}
          />
        </div>

        <div className="w-full sm:w-1/2 sm:flex-1 min-w-0">
          <Select
            labelColor="text-gray-700"
            options={structureOptions}
            value={structureId}
            onChange={handleStructureChange}
            icon={<BuildingIcon className="w-5 h-5 text-gray-700" />}
          />
        </div>
      </div>

      {campusId && structureOptions.length === 0 && (
        <p className="text-xs font-medium text-gray-500">
          Este campus no tiene edificios registrados.
        </p>
      )}

      {error && <p className="text-sm font-medium text-red-500">{error}</p>}

      <p className="text-xs text-gray-600 leading-relaxed font-medium">
        La publicación de reportes falsos, malintencionados o con contenido inapropiado puede acarrear sanciones, bloqueo de cuenta o la suspensión de privilegios en el sistema.
      </p>

      <div className="flex items-center justify-end gap-4 pt-2">
        <Button
          color="red"
          variant="solid"
          size="md"
          width="md"
          onClick={onDiscard}
          className="font-bold tracking-wide"
        >
          Descartar
        </Button>

        <Button
          color="blue"
          variant="solid"
          size="md"
          width="md"
          onClick={handlePublish}
          disabled={!canPublish}
          className="font-bold tracking-wide"
        >
          {isSubmitting ? 'Publicando...' : 'Publicar'}
        </Button>
      </div>
    </Panel>
  );
};
