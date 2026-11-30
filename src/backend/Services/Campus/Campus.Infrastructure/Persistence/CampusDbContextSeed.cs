using Campus.Domain.Entities;
using Campus.Domain.ValueObjects;
using Microsoft.EntityFrameworkCore;
using CampusEntity = Campus.Domain.Entities.Campus;
using StructureEntity = Campus.Domain.Entities.Structure;

namespace Campus.Infrastructure.Persistence;

public static class CampusDbContextSeed
{
    public static async Task SeedAsync(CampusDbContext context)
    {
        if (await context.Buildings.AnyAsync(b => b.Name == "Clotario Blest") &&
            await context.Buildings.AnyAsync(b => b.Name == "Casona Malmus")) return;

        if (await context.Campuses.AnyAsync())
        {
            context.Rooms.RemoveRange(context.Rooms);
            context.Structures.RemoveRange(context.Structures);
            context.Buildings.RemoveRange(context.Buildings);
            context.Campuses.RemoveRange(context.Campuses);
            context.Categories.RemoveRange(context.Categories);
            await context.SaveChangesAsync();
        }

        var catAula = new Category("Aula", "book", "Edificio de aulas académicas y salas de clases", 1);
        var catAdministracion = new Category("Administración y Oficinas", "building", "Dependencias administrativas, oficinas y servicios institucionales", 2);
        var catBiblioteca = new Category("Biblioteca y Estudio", "study", "Bibliotecas y salas de estudio", 3);
        var catLaboratorio = new Category("Laboratorios", "computer", "Laboratorios tecnológicos y de investigación", 4);
        var catAlimentacion = new Category("Cafetería y Casino", "coffee", "Casinos, comedores y cafeterías", 5);
        var catDeportes = new Category("Deportes y Áreas Verdes", "users", "Canchas deportivas, gimnasios y áreas recreativas", 6);
        var catEstacionamiento = new Category("Estacionamiento", "door", "Zonas de estacionamiento vehicular y bicicletas", 7);

        await context.Categories.AddRangeAsync(
            catAula,
            catAdministracion,
            catBiblioteca,
            catLaboratorio,
            catAlimentacion,
            catDeportes,
            catEstacionamiento
        );

        var campusSanJuanPablo = new CampusEntity(
            "Campus San Juan Pablo II",
            "Rudecindo Ortega 02950, Temuco",
            new Coordinate(-38.70258705210351, -72.54796766306328),
            zoom: 16.00m,
            pitch: 50.00m,
            bearing: -20.00m
        );

        var campusSanFrancisco = new CampusEntity(
            "Campus San Francisco",
            "Manuel Montt 56, Temuco",
            new Coordinate(-38.7378420, -72.6017836),
            zoom: 16.50m,
            pitch: 50.00m,
            bearing: -20.00m
        );

        var campusLuisRivas = new CampusEntity(
            "Campus Dr. Luis Rivas del Canto",
            "Rudecindo Ortega 03690, Temuco",
            new Coordinate(-38.698095921143256, -72.54603098119483),
            zoom: 16.00m,
            pitch: 50.00m,
            bearing: -20.00m
        );

        var campusMenchacaLira = new CampusEntity(
            "Campus Mons. Alejandro Menchaca Lira",
            "Av. Alemania 0422, Temuco",
            new Coordinate(-38.735977541264724, -72.60753510927255),
            zoom: 16.00m,
            pitch: 50.00m,
            bearing: -20.00m
        );

        var campusContrerasNavia = new CampusEntity(
            "Campus Mons. Sergio Contreras Navia",
            "Av. Alemania 0211, Temuco",
            new Coordinate(-38.735988043073604, -72.60445793831946),
            zoom: 16.00m,
            pitch: 50.00m,
            bearing: -20.00m
        );

        await context.Campuses.AddRangeAsync(
            campusSanJuanPablo,
            campusSanFrancisco,
            campusLuisRivas,
            campusMenchacaLira,
            campusContrerasNavia
        );

        var horarioGeneralApertura = new TimeOnly(8, 0);
        var horarioGeneralCierre = new TimeOnly(21, 0);

        // =====================================================================
        // CAMPUS SAN JUAN PABLO II (Edificios 1 al 17)
        // =====================================================================
        var faad = new Building(
            "FAAD",
            5,
            new Coordinate(-38.70420284285198, -72.54970950229118),
            campusSanJuanPablo,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var diseno = new Building(
            "Diseño",
            2,
            new Coordinate(-38.70381721809167, -72.54934703011469),
            campusSanJuanPablo,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var agustinaHidalgo = new Building(
            "Agustina Hidalgo",
            3,
            new Coordinate(-38.70387809540409, -72.54874104840168),
            campusSanJuanPablo,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var cjpEdificio4 = new Building(
            "Edificio 4",
            2,
            new Coordinate(-38.70351125683998, -72.5489697631166),
            campusSanJuanPablo,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var cjpEdificio5 = new Building(
            "Edificio 5",
            2,
            new Coordinate(-38.70356658941413, -72.54826212251005),
            campusSanJuanPablo,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var cjpEdificio6 = new Building(
            "Edificio 6",
            1,
            new Coordinate(-38.70345590018973, -72.54978899371268),
            campusSanJuanPablo,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var ricardoFerrando = new Building(
            "Ricardo Ferrando",
            5,
            new Coordinate(-38.703081071947835, -72.54920466606366),
            campusSanJuanPablo,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var adalbertoSalas = new Building(
            "Adalberto Salas",
            4,
            new Coordinate(-38.70238907106198, -72.54821132359),
            campusSanJuanPablo,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var cjpEdificio9 = new Building(
            "Edificio 9",
            2,
            new Coordinate(-38.702375419657315, -72.54764280993957),
            campusSanJuanPablo,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var waldoMerchant = new Building(
            "WaldoMerchant",
            4,
            new Coordinate(-38.701950859757154, -72.54752910719351),
            campusSanJuanPablo,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var cjpEdificio11 = new Building(
            "Edificio 11",
            2,
            new Coordinate(-38.7014860283189, -72.54696563166752),
            campusSanJuanPablo,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var complejoDeportivo = new Building(
            "Complejo Deportivo",
            2,
            new Coordinate(-38.701308741128464, -72.54642730645514),
            campusSanJuanPablo,
            catDeportes,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var cjpEdificio13 = new Building(
            "Edificio 13",
            2,
            new Coordinate(-38.70099381133558, -72.54619149297623),
            campusSanJuanPablo,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var cjpEdificio14 = new Building(
            "Edificio 14",
            2,
            new Coordinate(-38.70227139017296, -72.54711339765161),
            campusSanJuanPablo,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var cjpEdificio15 = new Building(
            "Edificio 15",
            2,
            new Coordinate(-38.70333176948504, -72.5483076939775),
            campusSanJuanPablo,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var cjpEdificio16 = new Building(
            "Edificio 16",
            2,
            new Coordinate(-38.702421443347234, -72.54563664952443),
            campusSanJuanPablo,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var cjpEdificio17 = new Building(
            "Edificio 17",
            2,
            new Coordinate(-38.70215285928244, -72.5466874024637),
            campusSanJuanPablo,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        // =====================================================================
        // CAMPUS SAN FRANCISCO (Edificios 1 al 17 y 21)
        // =====================================================================
        var csfEdificio1 = new Building(
            "Edificio 1",
            1,
            new Coordinate(-38.737068, -72.601638),
            campusSanFrancisco,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var csfEdificio2 = new Building(
            "Edificio 2",
            3,
            new Coordinate(-38.737470, -72.601848),
            campusSanFrancisco,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var csfEdificio3 = new Building(
            "Edificio 3",
            4,
            new Coordinate(-38.737638, -72.602202),
            campusSanFrancisco,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var csfEdificio4 = new Building(
            "Edificio 4",
            2,
            new Coordinate(-38.737731, -72.601946),
            campusSanFrancisco,
            catBiblioteca,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var csfEdificio5 = new Building(
            "Edificio 5",
            2,
            new Coordinate(-38.737504, -72.601874),
            campusSanFrancisco,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var csfEdificio6 = new Building(
            "Edificio 6",
            1,
            new Coordinate(-38.737849, -72.602315),
            campusSanFrancisco,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var csfEdificio7 = new Building(
            "Edificio 7",
            3,
            new Coordinate(-38.737954, -72.602218),
            campusSanFrancisco,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var csfEdificio8 = new Building(
            "Edificio 8",
            2,
            new Coordinate(-38.738116, -72.602440),
            campusSanFrancisco,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var csfEdificio9 = new Building(
            "Edificio 9",
            2,
            new Coordinate(-38.738349, -72.602359),
            campusSanFrancisco,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var csfEdificio10 = new Building(
            "Edificio 10",
            1,
            new Coordinate(-38.738614, -72.602729),
            campusSanFrancisco,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var cardenalRaulSilvaHenriquez = new Building(
            "Cardenal Raúl Silva Henríquez",
            3,
            new Coordinate(-38.737417, -72.601904),
            campusSanFrancisco,
            catBiblioteca,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var teresaDuran = new Building(
            "Teresa Durán",
            4,
            new Coordinate(-38.738735, -72.601843),
            campusSanFrancisco,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var ronaldoMunoz = new Building(
            "Ronaldo Muñoz",
            3,
            new Coordinate(-38.738507, -72.601760),
            campusSanFrancisco,
            catLaboratorio,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var pabloAndresArnaudon = new Building(
            "Pablo Andrés Arnaudon",
            4,
            new Coordinate(-38.738281, -72.601565),
            campusSanFrancisco,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var csfEdificio15 = new Building(
            "Edificio 15",
            3,
            new Coordinate(-38.738082, -72.601469),
            campusSanFrancisco,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var clotarioBlest = new Building(
            "Clotario Blest",
            5,
            new Coordinate(-38.737750, -72.601341),
            campusSanFrancisco,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var csfEdificio17 = new Building(
            "Edificio 17",
            1,
            new Coordinate(-38.737372, -72.601313),
            campusSanFrancisco,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var csfEdificio21 = new Building(
            "Edificio 21",
            3,
            new Coordinate(-38.737407, -72.602470),
            campusSanFrancisco,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        // =====================================================================
        // OTROS CAMPUS (Edificios base para integridad de endpoints y E2E)
        // =====================================================================
        var lrModuloAcademico = new Building(
            "Módulo Académico",
            3,
            new Coordinate(-38.69799592114325, -72.54593098119483),
            campusLuisRivas,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var mlCasonaMalmus = new Building(
            "Casona Malmus",
            2,
            new Coordinate(-38.73587754126472, -72.60743510927254),
            campusMenchacaLira,
            catAdministracion,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        var cnSalas = new Building(
            "Edificio 3: Salas",
            1,
            new Coordinate(-38.7358880430736, -72.60435793831945),
            campusContrerasNavia,
            catAula,
            horarioGeneralApertura,
            horarioGeneralCierre
        );

        await context.Buildings.AddRangeAsync(
            // Campus San Juan Pablo II
            faad,
            diseno,
            agustinaHidalgo,
            cjpEdificio4,
            cjpEdificio5,
            cjpEdificio6,
            ricardoFerrando,
            adalbertoSalas,
            cjpEdificio9,
            waldoMerchant,
            cjpEdificio11,
            complejoDeportivo,
            cjpEdificio13,
            cjpEdificio14,
            cjpEdificio15,
            cjpEdificio16,
            cjpEdificio17,
            // Campus San Francisco
            csfEdificio1,
            csfEdificio2,
            csfEdificio3,
            csfEdificio4,
            csfEdificio5,
            csfEdificio6,
            csfEdificio7,
            csfEdificio8,
            csfEdificio9,
            csfEdificio10,
            cardenalRaulSilvaHenriquez,
            teresaDuran,
            ronaldoMunoz,
            pabloAndresArnaudon,
            csfEdificio15,
            clotarioBlest,
            csfEdificio17,
            csfEdificio21,
            // Otros Campus
            lrModuloAcademico,
            mlCasonaMalmus,
            cnSalas
        );

        var rooms = new List<Room>();

        void AddRooms(Building building, params (string Name, int Floor)[] definitions)
        {
            foreach (var (name, floor) in definitions)
            {
                rooms.Add(new Room(name, floor, building));
            }
        }

        // Salas Campus San Juan Pablo II
        AddRooms(faad,
            ("CJP01_115", 1), ("CJP01_120", 1), ("CJP01_125", 1), ("CJP01_130", 1),
            ("CJP01_135", 1), ("CJP01_150", 1), ("CJP01_310", 3), ("CJP01_330", 3),
            ("CJP01_350", 3), ("CJP01_410", 4), ("CJP01_420", 4), ("CJP01_430", 4),
            ("CJP01_450", 4), ("CJP01_510", 5), ("CJP01_550", 5)
        );

        AddRooms(diseno,
            ("CJP02_105", 1), ("CJP02_110", 1), ("CJP02_115", 1), ("CJP02_120", 1),
            ("CJP02_125", 1), ("CJP02_130", 1), ("CJP02_150", 1), ("CJP02_210", 2),
            ("CJP02_212", 2), ("CJP02_214", 2), ("CJP02_216", 2), ("CJP02_218", 2)
        );

        AddRooms(agustinaHidalgo,
            ("CJP03_103", 1), ("CJP03_105", 1), ("CJP03_107", 1), ("CJP03_109", 1),
            ("CJP03_301", 3), ("CJP03_302", 3), ("CJP03_303", 3), ("CJP03_304", 3)
        );

        AddRooms(ricardoFerrando,
            ("CJP07_101", 1), ("CJP07_103", 1), ("CJP07_107", 1), ("CJP07_117", 1),
            ("CJP07_132", 1), ("CJP07_134", 1), ("CJP07_175", 1), ("CJP07_201", 2),
            ("CJP07_203", 2), ("CJP07_215", 2), ("CJP07_217", 2), ("CJP07_232", 2),
            ("CJP07_234", 2), ("CJP07_236", 2), ("CJP07_238", 2), ("CJP07_261", 2),
            ("CJP07_263", 2), ("CJP07_265", 2), ("CJP07_275", 2), ("CJP07_301", 3),
            ("CJP07_317", 3), ("CJP07_325", 3), ("CJP07_332", 3), ("CJP07_334", 3),
            ("CJP07_350", 3), ("CJP07_361", 3), ("CJP07_363", 3), ("CJP07_365", 3),
            ("CJP07_375", 3), ("CJP07_432", 4), ("CJP07_461", 4), ("CJP07_463", 4),
            ("CJP07_465", 4), ("CJP07_475", 4), ("CJP07_590", 5)
        );

        AddRooms(adalbertoSalas,
            ("CJP08_102", 1), ("CJP08_105", 1), ("CJP08_108", 1), ("CJP08_125", 1),
            ("CJP08_135", 1), ("CJP08_136", 1), ("CJP08_139", 1), ("CJP08_146", 1),
            ("CJP08_162", 1), ("CJP08_165", 1), ("CJP08_170", 1), ("CJP08_175", 1),
            ("CJP08_180", 1), ("CJP08_185", 1), ("CJP08_190", 1), ("CJP08_195", 1),
            ("CJP08_260", 2), ("CJP08_262", 2), ("CJP08_268", 2), ("CJP08_270", 2),
            ("CJP08_275", 2), ("CJP08_280", 2), ("CJP08_285", 2), ("CJP08_290", 2),
            ("CJP08_362", 3), ("CJP08_365", 3), ("CJP08_370", 3), ("CJP08_375", 3),
            ("CJP08_380", 3), ("CJP08_385", 3), ("CJP08_390", 3), ("CJP08_462", 4),
            ("CJP08_465", 4), ("CJP08_470", 4), ("CJP08_475", 4), ("CJP08_480", 4),
            ("CJP08_485", 4), ("CJP08_490", 4)
        );

        AddRooms(waldoMerchant,
            ("CJP10_110", 1), ("CJP10_120", 1), ("CJP10_125", 1), ("CJP10_155", 1),
            ("CJP10_165", 1), ("CJP10_203", 2), ("CJP10_205", 2), ("CJP10_210", 2),
            ("CJP10_225", 2), ("CJP10_230", 2), ("CJP10_305", 3), ("CJP10_307", 3),
            ("CJP10_310", 3), ("CJP10_315", 3), ("CJP10_320", 3), ("CJP10_325", 3),
            ("CJP10_330", 3), ("CJP10_403", 4), ("CJP10_405", 4), ("CJP10_410", 4),
            ("CJP10_415", 4), ("CJP10_420", 4), ("CJP10_425", 4), ("CJP10_430", 4),
            ("CJP10_435", 4)
        );

        AddRooms(complejoDeportivo,
            ("CJP12_100", 1), ("CJP12_150", 1), ("CJP12_155", 1), ("CJP12_160", 1),
            ("CJP12_165", 1), ("CJP12_180", 1), ("CJP12_190", 1), ("CJP12_205", 2),
            ("CJP12_210", 2), ("CJP12_215", 2), ("CJP12_220", 2), ("CJP12_225", 2),
            ("CJP12_244", 2), ("CJP12_246", 2), ("CJP12_250", 2), ("CJP12_255", 2),
            ("CJP12_260", 2), ("CJP12_265", 2)
        );

        // Salas Campus San Francisco
        AddRooms(csfEdificio3,
            ("CSF03_130", 1), ("CSF03_110", 1), ("CSF03_120", 1), ("CSF03_210", 2),
            ("CSF03_220", 2), ("CSF03_230", 2), ("CSF03_310", 3), ("CSF03_320", 3),
            ("CSF03_330", 3), ("CSF03_410", 4), ("CSF03_420", 4)
        );

        AddRooms(cardenalRaulSilvaHenriquez,
            ("CSF11_215", 2), ("CSF11_220", 2), ("CSF11_225", 2), ("CSF11_235", 2),
            ("CSF11_240", 2), ("CSF11_245", 2), ("CSF11_250", 2), ("CSF11_260", 2),
            ("CSF11_315", 3), ("CSF11_320", 3), ("CSF11_325", 3), ("CSF11_330", 3),
            ("CSF11_335", 3), ("CSF11_340", 3), ("CSF11_345", 3), ("CSF11_350", 3),
            ("CSF11_360", 3)
        );

        AddRooms(teresaDuran,
            ("CSF12_111", 1), ("CSF12_112", 1), ("CSF12_151", 1), ("CSF12_154", 1),
            ("CSF12_155", 1), ("CSF12_156", 1), ("CSF12_157", 1), ("CSF12_161", 1),
            ("CSF12_162", 1), ("CSF12_251", 2), ("CSF12_254", 2), ("CSF12_255", 2),
            ("CSF12_256", 2), ("CSF12_257", 2), ("CSF12_258", 2), ("CSF12_259", 2),
            ("CSF12_260", 2), ("CSF12_311", 3), ("CSF12_312", 3), ("CSF12_353", 3),
            ("CSF12_354", 3), ("CSF12_355", 3), ("CSF12_356", 3), ("CSF12_357", 3),
            ("CSF12_411", 4), ("CSF12_412", 4), ("CSF12_453", 4), ("CSF12_454", 4),
            ("CSF12_455", 4), ("CSF12_456", 4), ("CSF12_457", 4)
        );

        AddRooms(ronaldoMunoz,
            ("CSF13_301", 3), ("CSF13_302", 3)
        );

        AddRooms(pabloAndresArnaudon,
            ("CSF14_110", 1), ("CSF14_120", 1), ("CSF14_130", 1), ("CSF14_135", 1),
            ("CSF14_140", 1), ("CSF14_150", 1), ("CSF14_160", 1), ("CSF14_180", 1),
            ("CSF14_211", 2), ("CSF14_212", 2), ("CSF14_213", 2), ("CSF14_214", 2),
            ("CSF14_216", 2), ("CSF14_220", 2), ("CSF14_221", 2), ("CSF14_310", 3),
            ("CSF14_313", 3), ("CSF14_314", 3), ("CSF14_315", 3), ("CSF14_316", 3),
            ("CSF14_320", 3), ("CSF14_334", 3), ("CSF14_410", 4), ("CSF14_420", 4),
            ("CSF14_451", 4), ("CSF14_457", 4), ("CSF14_458", 4)
        );

        AddRooms(clotarioBlest,
            ("CSF16_110", 1), ("CSF16_120", 1), ("CSF16_131", 1), ("CSF16_140", 1),
            ("CSF16_150", 1), ("CSF16_170", 1), ("CSF16_175", 1), ("CSF16_180", 1),
            ("CSF16_185", 1), ("CSF16_210", 2), ("CSF16_220", 2), ("CSF16_230", 2),
            ("CSF16_240", 2), ("CSF16_285", 2), ("CSF16_310", 3), ("CSF16_360", 3),
            ("CSF16_375", 3), ("CSF16_385", 3), ("CSF16_460", 4), ("CSF16_470", 4),
            ("CSF16_480", 4), ("CSF16_561", 5)
        );

        // Salas Otros Campus
        AddRooms(lrModuloAcademico,
            ("CRC03_101", 1), ("CRC03_120", 1), ("CRC03_130", 1), ("CRC03_202", 2),
            ("CRC03_225", 2), ("CRC03_220", 2), ("CRC03_230", 2), ("CRC03_301", 3),
            ("CRC03_302", 3), ("CRC03_320", 3), ("CRC03_325", 3), ("CRC03_330", 3)
        );

        AddRooms(cnSalas,
            ("CSC03_106", 1), ("CSC03_116", 1), ("CSC03_118", 1), ("CSC03_135", 1)
        );

        await context.Rooms.AddRangeAsync(rooms);

        var structures = new[]
        {
            // Estructuras Campus San Juan Pablo II
            new StructureEntity("Estacionamiento Principal", new Coordinate(-38.701793, -72.547041), campusSanJuanPablo, catEstacionamiento),
            new StructureEntity("Estacionamiento Acceso Poniente", new Coordinate(-38.702695, -72.549005), campusSanJuanPablo, catEstacionamiento),
            new StructureEntity("Estacionamiento Oriente", new Coordinate(-38.702079, -72.545935), campusSanJuanPablo, catEstacionamiento),
            new StructureEntity("Cancha de Fútbol", new Coordinate(-38.701434, -72.545118), campusSanJuanPablo, catDeportes),
            new StructureEntity("Canchas de Básquetbol", new Coordinate(-38.701743, -72.546398), campusSanJuanPablo, catDeportes),
            new StructureEntity("Canchas de Tenis", new Coordinate(-38.702051, -72.546168), campusSanJuanPablo, catDeportes),

            // Estructuras Campus San Francisco
            new StructureEntity("Estacionamiento Principal", new Coordinate(-38.738504, -72.602637), campusSanFrancisco, catEstacionamiento),
            new StructureEntity("Casino y Comedor Central", new Coordinate(-38.738403, -72.602382), campusSanFrancisco, catAlimentacion),
            new StructureEntity("Cafetería Patio Central", new Coordinate(-38.737805, -72.602290), campusSanFrancisco, catAlimentacion),
            new StructureEntity("Área de Calistenia", new Coordinate(-38.737974, -72.602255), campusSanFrancisco, catDeportes),
            new StructureEntity("Áreas Verdes Centrales", new Coordinate(-38.737292, -72.601302), campusSanFrancisco, catDeportes)
        };

        await context.Structures.AddRangeAsync(structures);

        await context.SaveChangesAsync();
    }
}
