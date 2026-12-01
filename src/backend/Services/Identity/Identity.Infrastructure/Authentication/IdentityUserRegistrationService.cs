using ErrorOr;
using Identity.Application.DTOs;
using Identity.Application.Interfaces;
using Identity.Domain.Entities;
using Microsoft.AspNetCore.Identity;

namespace Identity.Infrastructure.Authentication;

public sealed class IdentityUserRegistrationService(
    UserManager<User> userManager,
    RoleManager<Role> roleManager) : IUserRegistrationService
{
    public async Task<ErrorOr<RegisteredUserResponse>> RegisterAsync(
        RegisterRequest request,
        CancellationToken cancellationToken = default)
    {
        if (string.IsNullOrWhiteSpace(request.Email) ||
            string.IsNullOrWhiteSpace(request.Password) ||
            string.IsNullOrWhiteSpace(request.Name))
        {
            return Error.Validation(
                code: "Identity.Register.InvalidRequest",
                description: "Name, email, and password are required.");
        }

        var existingUser = await userManager.FindByEmailAsync(request.Email.Trim());
        if (existingUser is not null)
        {
            return Error.Failure(
                code: "Identity.Register.Failed",
                description: "Unable to register the user.");
        }

        if (!string.IsNullOrWhiteSpace(request.Role)
            && !string.Equals(request.Role, Role.Student, StringComparison.OrdinalIgnoreCase))
        {
            return Error.Validation(
                code: "Identity.Register.RoleNotAllowed",
                description: "Only the Student role can be requested on registration.");
        }

        var user = User.Create(request.Name, request.Email);
        var result = await userManager.CreateAsync(user, request.Password);

        if (!result.Succeeded)
        {
            var reasons = new List<string>();
            foreach (var error in result.Errors)
            {
                reasons.Add(error.Description);
            }

            return Error.Validation(
                code: "Identity.Register.Rejected",
                description: string.Join(" ", reasons));
        }

        var roleName = Role.Student;

        if (!string.IsNullOrWhiteSpace(roleName) && await roleManager.RoleExistsAsync(roleName))
        {
            await userManager.AddToRoleAsync(user, roleName);
        }

        return new RegisteredUserResponse(
            user.Id,
            user.Name,
            user.Email ?? request.Email,
            roleName);
    }
}
