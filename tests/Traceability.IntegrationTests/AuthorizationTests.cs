using System.Net;
using System.Text;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc.Controllers;
using Microsoft.AspNetCore.Routing;

namespace Traceability.IntegrationTests;

// Lot 10b: who may call which route. The tests use the test authentication of TestAuth (no
// Keycloak, no real token): they check the rules of the roles route by route. The check of a real
// token is tried by hand (verification.md, section 19).
[Collection(ApiCollection.Name)]
public class AuthorizationTests(ApiFixture api)
{
    // The 13 routes of the API: 5 readings (GET), 5 writings (POST) and 3 corrections (POST: 2 since
    // lot 12a, 1 since lot 12b). The codes in the paths do not exist, and the bodies are empty: a
    // route that lets the caller in answers 400 or 404, which is neither 401 nor 403, and nothing is
    // written.
    public static TheoryData<string, string> Routes => new()
    {
        { "GET", "/farms" },
        { "GET", "/stations" },
        { "GET", "/stations/ZZ-NONE" },
        { "GET", "/batches" },
        { "GET", "/batches/ZZ-NONE" },
        { "POST", "/farms" },
        { "POST", "/stations" },
        { "POST", "/stations/ZZ-NONE/capabilities" },
        { "POST", "/batches" },
        { "POST", "/batches/ZZ-NONE/movements" },
        { "POST", "/batches/ZZ-NONE/movements/1/replace" },
        { "POST", "/batches/ZZ-NONE/movements/1/cancel" },
        { "POST", "/batches/ZZ-NONE/correct" },
    };

    // The correction routes (lot 12a, and lot 12b for the sheet of a batch): the role supervisor only.
    private static bool IsCorrection(string url) =>
        url.EndsWith("/replace", StringComparison.Ordinal) || url.EndsWith("/cancel", StringComparison.Ordinal) || url.EndsWith("/correct", StringComparison.Ordinal);

    private static async Task<HttpStatusCode> SendAsync(HttpClient client, string method, string url)
    {
        using var request = new HttpRequestMessage(new HttpMethod(method), url);
        if (method == "POST")
        {
            request.Content = new StringContent("{}", Encoding.UTF8, "application/json");
        }

        using var response = await client.SendAsync(request);
        return response.StatusCode;
    }

    private static void AssertLetIn(HttpStatusCode status)
    {
        Assert.NotEqual(HttpStatusCode.Unauthorized, status);
        Assert.NotEqual(HttpStatusCode.Forbidden, status);
    }

    [Theory]
    [MemberData(nameof(Routes))]
    public async Task Without_a_token_the_route_answers_401(string method, string url)
    {
        using var client = api.CreateClient(roles: null);

        Assert.Equal(HttpStatusCode.Unauthorized, await SendAsync(client, method, url));
    }

    [Theory]
    [MemberData(nameof(Routes))]
    public async Task A_reader_may_read_and_may_not_write_nor_correct(string method, string url)
    {
        using var client = api.CreateClient("reader");

        var status = await SendAsync(client, method, url);

        if (method == "POST")
        {
            Assert.Equal(HttpStatusCode.Forbidden, status);
        }
        else
        {
            AssertLetIn(status);
        }
    }

    [Theory]
    [MemberData(nameof(Routes))]
    public async Task A_writer_may_read_and_write_and_may_not_correct(string method, string url)
    {
        using var client = api.CreateClient("writer");

        var status = await SendAsync(client, method, url);

        if (IsCorrection(url))
        {
            Assert.Equal(HttpStatusCode.Forbidden, status);
        }
        else
        {
            AssertLetIn(status);
        }
    }

    // Lot 12a: the supervisor reads and corrects, and does not enter data (farms, stations, batches,
    // movements).
    [Theory]
    [MemberData(nameof(Routes))]
    public async Task A_supervisor_may_read_and_correct_and_may_not_enter_data(string method, string url)
    {
        using var client = api.CreateClient("supervisor");

        var status = await SendAsync(client, method, url);

        if (method == "GET" || IsCorrection(url))
        {
            AssertLetIn(status);
        }
        else
        {
            Assert.Equal(HttpStatusCode.Forbidden, status);
        }
    }

    // Lot 12b: the auditor reads everything, including the names of the authors, and changes
    // nothing: no entry, no correction.
    [Theory]
    [MemberData(nameof(Routes))]
    public async Task An_auditor_may_read_and_may_not_write_nor_correct(string method, string url)
    {
        using var client = api.CreateClient("auditor");

        var status = await SendAsync(client, method, url);

        if (method == "POST")
        {
            Assert.Equal(HttpStatusCode.Forbidden, status);
        }
        else
        {
            AssertLetIn(status);
        }
    }

    [Theory]
    [MemberData(nameof(Routes))]
    public async Task A_caller_with_another_role_gets_403_everywhere(string method, string url)
    {
        using var client = api.CreateClient("other");

        Assert.Equal(HttpStatusCode.Forbidden, await SendAsync(client, method, url));
    }

    // A new route changes the number below: add it to Routes above, and give it a policy.
    [Fact]
    public void Every_route_of_the_controllers_asks_for_a_policy()
    {
        var routes = api.Factory.Services
            .GetRequiredService<EndpointDataSource>()
            .Endpoints
            .Where(endpoint => endpoint.Metadata.GetMetadata<ControllerActionDescriptor>() is not null)
            .ToList();

        Assert.Equal(13, routes.Count);

        var withoutPolicy = routes
            .Where(endpoint => !endpoint.Metadata
                .GetOrderedMetadata<IAuthorizeData>()
                .Any(rule => !string.IsNullOrEmpty(rule.Policy)))
            .Select(endpoint => endpoint.DisplayName)
            .ToList();

        Assert.Empty(withoutPolicy);
    }
}
