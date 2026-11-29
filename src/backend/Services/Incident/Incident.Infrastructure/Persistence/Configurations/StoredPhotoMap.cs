using Incident.Domain.Entities;
using MongoDB.Bson.Serialization;

namespace Incident.Infrastructure.Persistence.Configurations;

public class StoredPhotoMap : BsonClassMap<StoredPhoto>
{
    public StoredPhotoMap()
    {
        AutoMap();

        MapMember(x => x.Id).SetElementName("id");
        MapMember(x => x.Data).SetElementName("data");
        MapMember(x => x.ContentType).SetElementName("content_type");
        MapMember(x => x.Width).SetElementName("width");
        MapMember(x => x.Height).SetElementName("height");
        MapMember(x => x.SizeBytes).SetElementName("size_bytes");
        MapMember(x => x.CreatedAt).SetElementName("created_at");
    }
}
