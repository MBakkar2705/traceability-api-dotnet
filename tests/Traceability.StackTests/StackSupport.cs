using System.Globalization;
using System.Net;
using System.Net.Http.Json;
using System.Text.Json;

namespace Traceability.StackTests;

// Where the stack is and how to log in. Everything comes from environment variables: no address
// and no password is written in the repository.
internal static class StackSettings
{
    public static string? ApiUrl => Environment.GetEnvironmentVariable("STACK_API_URL");

    public static string KeycloakUrl =>
        Environment.GetEnvironmentVariable("STACK_KEYCLOAK_URL") ?? "http://localhost:8180";

    public static string? UserPassword => Environment.GetEnvironmentVariable("STACK_USER_PASSWORD");

    public static bool HasNoRoleAccount => Environment.GetEnvironmentVariable("STACK_NOROLE_ACCOUNT") == "yes";

    public static bool IsConfigured => !string.IsNullOrEmpty(ApiUrl) && !string.IsNullOrEmpty(UserPassword);
}

// A [Fact] that skips itself when the stack is not there (xUnit 2 cannot skip at run time, so the
// condition is read when the attribute is created). NeedsNoRoleAccount: the scenario needs the
// account norole-test, which the CI job creates and the demo stack does not have.
public sealed class StackFactAttribute : FactAttribute
{
    private bool _needsNoRoleAccount;

    public StackFactAttribute()
    {
        if (!StackSettings.IsConfigured)
        {
            Skip = "The stack is not available: STACK_API_URL and STACK_USER_PASSWORD are not set.";
        }
    }

    public bool NeedsNoRoleAccount
    {
        get => _needsNoRoleAccount;
        set
        {
            _needsNoRoleAccount = value;
            if (value && StackSettings.IsConfigured && !StackSettings.HasNoRoleAccount)
            {
                Skip = "The account norole-test is not available: STACK_NOROLE_ACCOUNT is not set to yes.";
            }
        }
    }
}

internal static class Days
{
    public static string Yesterday => DateTime.UtcNow.AddDays(-1).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);

    public static string TwoDaysAgo => DateTime.UtcNow.AddDays(-2).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
}

// A real token asked to Keycloak with the password grant of the client traceability-trial, like
// Get-Trial in docs/recette-outils.ps1. The token is never printed.
public sealed record Login(HttpStatusCode Status, string? AccessToken, string? TokenType, int ExpiresIn)
{
    public JsonElement Claims()
    {
        var payload = AccessToken!.Split('.')[1].Replace('-', '+').Replace('_', '/');
        payload = payload.PadRight(payload.Length + (4 - payload.Length % 4) % 4, '=');
        return JsonDocument.Parse(Convert.FromBase64String(payload)).RootElement.Clone();
    }
}

internal static class Keycloak
{
    private static readonly HttpClient Http = new();

    public static async Task<Login> LoginAsync(string user)
    {
        using var form = new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["grant_type"] = "password",
            ["client_id"] = "traceability-trial",
            ["username"] = user,
            ["password"] = StackSettings.UserPassword!,
        });
        using var response = await Http.PostAsync(
            $"{StackSettings.KeycloakUrl}/realms/traceability/protocol/openid-connect/token", form);
        if (response.StatusCode != HttpStatusCode.OK)
        {
            return new Login(response.StatusCode, null, null, 0);
        }

        using var json = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        var root = json.RootElement;
        return new Login(
            response.StatusCode,
            root.GetProperty("access_token").GetString(),
            root.GetProperty("token_type").GetString(),
            root.GetProperty("expires_in").GetInt32());
    }

    // A login that must work: a scenario that needs a token fails here, with the status, if not.
    public static async Task<Login> LoginOkAsync(string user)
    {
        var login = await LoginAsync(user);
        Assert.True(login.Status == HttpStatusCode.OK, $"Keycloak refused the login of {user}: {(int)login.Status}.");
        return login;
    }
}

public sealed record ApiAnswer(HttpStatusCode Status, string Body)
{
    public JsonElement Json => JsonDocument.Parse(Body).RootElement.Clone();
}

internal static class StackApi
{
    private static readonly Lazy<HttpClient> Http =
        new(() => new HttpClient { BaseAddress = new Uri(StackSettings.ApiUrl!) });

    public static Task<ApiAnswer> GetAsync(string path, Login? login) =>
        SendAsync(HttpMethod.Get, path, login, null);

    public static Task<ApiAnswer> PostAsync(string path, object body, Login? login) =>
        SendAsync(HttpMethod.Post, path, login, body);

    private static async Task<ApiAnswer> SendAsync(HttpMethod method, string path, Login? login, object? body)
    {
        using var request = new HttpRequestMessage(method, path);
        if (login?.AccessToken is not null)
        {
            request.Headers.Authorization = new("Bearer", login.AccessToken);
        }

        if (body is not null)
        {
            request.Content = JsonContent.Create(body);
        }

        using var response = await Http.Value.SendAsync(request);
        return new ApiAnswer(response.StatusCode, await response.Content.ReadAsStringAsync());
    }
}
