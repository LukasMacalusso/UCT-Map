using Incident.Application.DTOs;
using Incident.Application.Handlers;
using Microsoft.AspNetCore.Mvc;
using System.Threading.Tasks;
using System.Linq;
using Microsoft.AspNetCore.Http;
using Incident.Application.Common;
using ErrorOr;
using MongoDB.Bson;
using Microsoft.AspNetCore.Authorization;
using Incident.API.Common;
namespace Incident.API.Controllers;

[ApiController]
[Route("api/incident/lost-objects")]
public class LostObjectsController : ControllerBase
{
    private readonly ILostObjectHandler _lostObjectHandler;



    public LostObjectsController(ILostObjectHandler lostObjectHandler)
    {
        _lostObjectHandler = lostObjectHandler;
    }

    [HttpPost]
    [Consumes("application/json")]
    public async Task<IActionResult> Create([FromBody] CreateLostObjectRequest request)
    {
        var userRefId = JwtUserIdReader.GetUserIdToken(Request.Headers.Authorization.ToString());
        if (userRefId is null)
            return Unauthorized();

        request = request with { UserRefId = userRefId.Value };

        var result = await _lostObjectHandler.CreateObjectAsync(request);

        return result.Match(
            id => CreatedAtAction(nameof(GetById), new { id }, new { id }),
            errors => Problem(statusCode: StatusCodes.Status400BadRequest, title: errors.First().Description)
        );
    }

    [HttpPost]
    [Consumes("multipart/form-data")]
    [RequestSizeLimit(ApiRequestLimits.MaxRequestSizeBytes)]
    public async Task<IActionResult> CreateWithImages(
        [FromForm] string? request,
        [FromForm] List<IFormFile>? files,
        CancellationToken ct)
    {
        var (parsed, images, error) = await MultipartRequestReader
            .ReadAsync<CreateLostObjectRequest>(request, files, ct);

        if (error is not null)
            return Problem(statusCode: StatusCodes.Status400BadRequest, title: error);

        try
        {
            var userRefId = JwtUserIdReader.GetUserIdToken(Request.Headers.Authorization.ToString());
            if (userRefId is null)
                return Unauthorized();

            var data = parsed! with { UserRefId = userRefId.Value };

            var result = await _lostObjectHandler.CreateObjectAsync(data, images, ct);

            return result.Match(
                id => CreatedAtAction(nameof(GetById), new { id }, new { id }),
                errors => Problem(statusCode: StatusCodes.Status400BadRequest, title: errors.First().Description)
            );
        }
        finally
        {
            await MultipartRequestReader.DisposeImagesAsync(images);
        }
    }

    [HttpGet("{id}")]
    public async Task<IActionResult> GetById(string id)
    {
        var result = await _lostObjectHandler.GetByIdAsync(id);

        return result.Match(
            success => Ok(result.Value),
            errors =>
            {
                var firstError = errors.First();
                var statusCode = firstError.Type switch
                {
                    ErrorType.NotFound => StatusCodes.Status404NotFound,
                    _ => StatusCodes.Status400BadRequest
                };
                return Problem(statusCode: statusCode, title: firstError.Description);
            }
        );
    }

    [AllowAnonymous]
    [HttpGet("{id}/photos/{photoId}")]
    public async Task<IActionResult> GetPhoto(string id, string photoId)
    {
        var result = await _lostObjectHandler.GetPhotoAsync(id, photoId);
        Response.Headers["Cache-Control"] = "public, max-age=31536000, immutable";
        return result.Match(
            success => (IActionResult)File(result.Value.Data, result.Value.ContentType),
            errors =>
            {
                var firstError = errors.First();
                var statusCode = firstError.Type switch
                {
                    ErrorType.NotFound => StatusCodes.Status404NotFound,
                    _ => StatusCodes.Status400BadRequest
                };
                return Problem(statusCode: statusCode, title: firstError.Description);
            }
        );
    }
    [Authorize(Roles = "Admin,ObjectsOfficer,ComplaintsOfficer")]
    [HttpPatch("{id}/lost/status")]
    public async Task<IActionResult> UpdateStatus(string id, [FromBody] UpdateStatus status)
    {
        var result = await _lostObjectHandler.UpdateStatusAsync(id.ToString(), status);
        return result.Match(
            success => (IActionResult)NoContent(),
            errors =>
            {
                var firstError = errors.First();
                var statusCode = firstError.Type switch
                {
                    ErrorType.NotFound => StatusCodes.Status404NotFound,
                    _ => StatusCodes.Status400BadRequest
                };
                return Problem(statusCode: statusCode, title: firstError.Description);
            }
        );
    }
    [HttpGet]
    public async Task<IActionResult> Search([FromQuery] LostObjectSearchRequest request, CancellationToken ct)
    {
        var result = await _lostObjectHandler.SearchAsync(request, ct);
        return result.Match(
            page => Ok(page),
            errors =>
            {
                var firstError = errors.First();
                var statusCode = firstError.Type switch
                {
                    ErrorType.NotFound => StatusCodes.Status404NotFound,
                    _ => StatusCodes.Status400BadRequest
                };
                return Problem(statusCode: statusCode, title: firstError.Description);
            });
    }
    [HttpDelete("{id}")]
    [Authorize(Roles = "Admin,ObjectsOfficer,ComplaintsOfficer")]
    public async Task<IActionResult> Delete([FromRoute] string id)
    {
        var userRefRole = JwtUserIdReader.GetUserRoleToken(Request.Headers.Authorization.ToString());
        var userRefId = JwtUserIdReader.GetUserIdToken(Request.Headers.Authorization.ToString());
        var result = await _lostObjectHandler.DeleteAsync(id, userRefRole!, userRefId!.Value.ToString());
        return result.Match(
            page => Ok(page),
            errors =>
            {
                var firstError = errors.First();
                var statusCode = firstError.Type switch
                {
                    ErrorType.NotFound => StatusCodes.Status404NotFound,
                    _ => StatusCodes.Status400BadRequest
                };
                return Problem(statusCode: statusCode, title: firstError.Description);
            });
    }
}
