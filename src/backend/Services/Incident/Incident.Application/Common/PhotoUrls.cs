namespace Incident.Application.Common;

/// <summary>
/// URLs relativas con las que el front sirve las fotos. Son rutas públicas del
/// gateway (un &lt;img src&gt; no puede enviar el Bearer token).
/// </summary>
public static class PhotoUrls
{
    public static string ForLostObject(string lostObjectId, string photoId) =>
        $"/api/incident/lost-objects/{lostObjectId}/photos/{photoId}";

    public static string ForReport(string ticketId, string photoId) =>
        $"/api/incident/reports/{ticketId}/photos/{photoId}";
}
