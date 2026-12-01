namespace Incident.Domain.Entities;

public class GeoPoint
{
    public string Type { get; set; } = "Point";

    public double[] Coordinates { get; set; } = new double[2];

    public GeoPoint() { }

    public GeoPoint(double longitude, double latitude)
    {
        Type = "Point";
        Coordinates = new double[] { longitude, latitude };
    }
}
