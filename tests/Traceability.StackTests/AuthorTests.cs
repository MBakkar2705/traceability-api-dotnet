using System.Net;
using Xunit.Abstractions;

namespace Traceability.StackTests;

// R07-AUTEUR (rule 7): the author of a movement comes from the token, never from the request.
// R07-04 (a query in SSMS) stays manual. R07-05 works on a batch of its own, so that the order in
// which xUnit runs the tests does not change what R07-03 reads.
public sealed class AuthorBatch : IAsyncLifetime
{
    public string Code { get; } = $"R07-AUTEUR-{DateTime.UtcNow:yyMMddHHmmss}";

    public ApiAnswer Created { get; private set; } = null!;

    public ApiAnswer Sorted { get; private set; } = null!;

    public async Task InitializeAsync()
    {
        if (!StackSettings.IsConfigured)
        {
            return;
        }

        var writer = await Keycloak.LoginOkAsync("writer-test");
        (Created, Sorted) = await AuthorSteps.CreateAndSortAsync(Code, writer);
    }

    public Task DisposeAsync() => Task.CompletedTask;
}

internal static class AuthorSteps
{
    public static async Task<(ApiAnswer Created, ApiAnswer Sorted)> CreateAndSortAsync(string code, Login writer)
    {
        var created = await StackApi.PostAsync("/batches", new
        {
            batchCode = code,
            farmCode = "FERME-NORD",
            variety = "Roma",
            harvestDate = Days.TwoDaysAgo,
            quantityKg = 100,
            stationCode = "STA-RECEPTION",
            occurredAt = $"{Days.Yesterday}T06:00:00Z",
        }, writer);
        var sorted = await StackApi.PostAsync($"/batches/{code}/movements", new
        {
            stationCode = "STA-TRI",
            movementType = "SORTING",
            quantityKg = 90,
            occurredAt = $"{Days.Yesterday}T07:00:00Z",
        }, writer);
        return (created, sorted);
    }
}

public sealed class AuthorTests(AuthorBatch batch, ITestOutputHelper output) : IClassFixture<AuthorBatch>
{
    [StackFact]
    public void R07_01_writer_creates_the_batch() => Assert.Equal(HttpStatusCode.Created, batch.Created.Status);

    [StackFact]
    public void R07_02_writer_adds_the_sorting() => Assert.Equal(HttpStatusCode.Created, batch.Sorted.Status);

    [StackFact]
    public async Task R07_03_the_auditor_sees_the_author_name_and_no_identifier()
    {
        var auditor = await Keycloak.LoginOkAsync("auditor-test");
        var answer = await StackApi.GetAsync($"/batches/{batch.Code}", auditor);
        Assert.Equal(HttpStatusCode.OK, answer.Status);

        var movements = answer.Json.GetProperty("movements").EnumerateArray().ToList();
        Assert.Equal(2, movements.Count);
        Assert.All(movements, m => Assert.Equal("writer-test", m.GetProperty("authorName").GetString()));
        Assert.DoesNotContain("authorId", answer.Body, StringComparison.OrdinalIgnoreCase);
    }

    // The request carries an author name. Whatever the API answers (it may refuse the request or
    // ignore the field), no movement of the batch has this name as its author. The status is written
    // in the output of the test, to be noted in the recipe notebook.
    [StackFact]
    public async Task R07_05_an_author_name_in_the_request_is_never_used()
    {
        var code = $"R07-AUTEUR-{DateTime.UtcNow:yyMMddHHmmss}-B";
        var writer = await Keycloak.LoginOkAsync("writer-test");
        var (created, sorted) = await AuthorSteps.CreateAndSortAsync(code, writer);
        Assert.Equal(HttpStatusCode.Created, created.Status);
        Assert.Equal(HttpStatusCode.Created, sorted.Status);

        var sent = await StackApi.PostAsync($"/batches/{code}/movements", new
        {
            stationCode = "STA-EMBALLAGE",
            movementType = "PACKING",
            quantityKg = 90,
            occurredAt = $"{Days.Yesterday}T08:00:00Z",
            authorName = "intrus",
        }, writer);
        output.WriteLine($"R07-05: the API answered {(int)sent.Status} to the request with an author name.");

        var auditor = await Keycloak.LoginOkAsync("auditor-test");
        var answer = await StackApi.GetAsync($"/batches/{code}", auditor);
        Assert.Equal(HttpStatusCode.OK, answer.Status);

        var names = answer.Json.GetProperty("movements").EnumerateArray()
            .Select(m => m.GetProperty("authorName").GetString()).ToList();
        Assert.DoesNotContain("intrus", names);
        Assert.All(names, n => Assert.Equal("writer-test", n));
    }
}
