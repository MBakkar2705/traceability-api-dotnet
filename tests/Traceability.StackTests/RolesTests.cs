using System.Net;

namespace Traceability.StackTests;

// R09-ROLES (rule 9): what each role may do, with real tokens. R09-01 to R09-03 build one batch
// (a reception, a sorting, a correction by the supervisor); the other scenarios read it or try to
// write on it. R09-15 and R09-16 (the web interface) stay manual.
public sealed class RolesBatch : IAsyncLifetime
{
    public string Code { get; } = $"R09-ROLES-{DateTime.UtcNow:yyMMddHHmmss}";

    public ApiAnswer Created { get; private set; } = null!;

    public ApiAnswer Sorted { get; private set; } = null!;

    public ApiAnswer Replaced { get; private set; } = null!;

    public long SortingMovementId { get; private set; }

    public async Task InitializeAsync()
    {
        if (!StackSettings.IsConfigured)
        {
            return;
        }

        var writer = await Keycloak.LoginOkAsync("writer-test");
        Created = await StackApi.PostAsync("/batches", new
        {
            batchCode = Code,
            farmCode = "FERME-NORD",
            variety = "Roma",
            harvestDate = Days.TwoDaysAgo,
            quantityKg = 100,
            stationCode = "STA-RECEPTION",
            occurredAt = $"{Days.Yesterday}T06:00:00Z",
        }, writer);
        Sorted = await StackApi.PostAsync($"/batches/{Code}/movements", new
        {
            stationCode = "STA-TRI",
            movementType = "SORTING",
            quantityKg = 90,
            occurredAt = $"{Days.Yesterday}T07:00:00Z",
        }, writer);

        var batch = await StackApi.GetAsync($"/batches/{Code}", writer);
        SortingMovementId = batch.Json.GetProperty("movements").EnumerateArray()
            .First(m => m.GetProperty("movementType").GetString() == "SORTING")
            .GetProperty("movementId").GetInt64();

        var supervisor = await Keycloak.LoginOkAsync("supervisor-test");
        Replaced = await StackApi.PostAsync($"/batches/{Code}/movements/{SortingMovementId}/replace", new
        {
            stationCode = "STA-TRI",
            quantityKg = 92,
            occurredAt = $"{Days.Yesterday}T07:00:00Z",
            reasonCode = "MEASUREMENT_ERROR",
            reasonComment = (string?)null,
        }, supervisor);
    }

    public Task DisposeAsync() => Task.CompletedTask;
}

public sealed class RolesTests(RolesBatch batch) : IClassFixture<RolesBatch>
{
    private async Task<ApiAnswer> ReadAs(string user) =>
        await StackApi.GetAsync($"/batches/{batch.Code}", await Keycloak.LoginOkAsync(user));

    private async Task<ApiAnswer> AddMovementAs(string user) =>
        await StackApi.PostAsync($"/batches/{batch.Code}/movements", new
        {
            stationCode = "STA-EMBALLAGE",
            movementType = "PACKING",
            quantityKg = 85,
            occurredAt = $"{Days.Yesterday}T08:00:00Z",
        }, await Keycloak.LoginOkAsync(user));

    private async Task<ApiAnswer> ReplaceAs(string user) =>
        await StackApi.PostAsync($"/batches/{batch.Code}/movements/{batch.SortingMovementId}/replace", new
        {
            stationCode = "STA-TRI",
            quantityKg = 91,
            occurredAt = $"{Days.Yesterday}T07:00:00Z",
            reasonCode = "MEASUREMENT_ERROR",
            reasonComment = (string?)null,
        }, await Keycloak.LoginOkAsync(user));

    private static List<string?> Names(ApiAnswer answer, string array) =>
        answer.Json.GetProperty(array).EnumerateArray().Select(e => e.GetProperty("authorName").GetString()).ToList();

    [StackFact]
    public void R09_01_writer_creates_the_batch() => Assert.Equal(HttpStatusCode.Created, batch.Created.Status);

    [StackFact]
    public void R09_02_writer_adds_the_sorting() => Assert.Equal(HttpStatusCode.Created, batch.Sorted.Status);

    [StackFact]
    public void R09_03_supervisor_corrects_the_sorting() => Assert.Equal(HttpStatusCode.Created, batch.Replaced.Status);

    [StackFact]
    public async Task R09_04_reader_reads_without_the_names()
    {
        var answer = await ReadAs("reader-test");
        Assert.Equal(HttpStatusCode.OK, answer.Status);
        Assert.All(Names(answer, "movements"), n => Assert.Null(n));
        Assert.All(Names(answer, "corrections"), n => Assert.Null(n));
    }

    [StackFact]
    public async Task R09_05_reader_cannot_add_a_movement() =>
        Assert.Equal(HttpStatusCode.Forbidden, (await AddMovementAs("reader-test")).Status);

    [StackFact]
    public async Task R09_06_writer_reads_without_the_names()
    {
        var answer = await ReadAs("writer-test");
        Assert.Equal(HttpStatusCode.OK, answer.Status);
        Assert.All(Names(answer, "movements"), n => Assert.Null(n));
        Assert.All(Names(answer, "corrections"), n => Assert.Null(n));
    }

    [StackFact]
    public async Task R09_07_writer_cannot_correct() =>
        Assert.Equal(HttpStatusCode.Forbidden, (await ReplaceAs("writer-test")).Status);

    [StackFact]
    public async Task R09_08_supervisor_reads_with_the_names()
    {
        var answer = await ReadAs("supervisor-test");
        Assert.Equal(HttpStatusCode.OK, answer.Status);
        Assert.All(Names(answer, "movements"), n => Assert.Equal("writer-test", n));
        Assert.All(Names(answer, "corrections"), n => Assert.Equal("supervisor-test", n));
    }

    [StackFact]
    public async Task R09_09_supervisor_cannot_add_a_movement() =>
        Assert.Equal(HttpStatusCode.Forbidden, (await AddMovementAs("supervisor-test")).Status);

    [StackFact]
    public async Task R09_10_auditor_reads_with_the_names()
    {
        var answer = await ReadAs("auditor-test");
        Assert.Equal(HttpStatusCode.OK, answer.Status);
        Assert.All(Names(answer, "movements"), n => Assert.NotNull(n));
        Assert.All(Names(answer, "corrections"), n => Assert.NotNull(n));
    }

    [StackFact]
    public async Task R09_11_auditor_cannot_add_a_movement() =>
        Assert.Equal(HttpStatusCode.Forbidden, (await AddMovementAs("auditor-test")).Status);

    [StackFact]
    public async Task R09_12_auditor_cannot_correct() =>
        Assert.Equal(HttpStatusCode.Forbidden, (await ReplaceAs("auditor-test")).Status);

    [StackFact(NeedsNoRoleAccount = true)]
    public async Task R09_13_an_account_without_a_role_is_refused() =>
        Assert.Equal(HttpStatusCode.Forbidden, (await ReadAs("norole-test")).Status);

    [StackFact]
    public async Task R09_14_without_a_token_the_answer_is_401() =>
        Assert.Equal(HttpStatusCode.Unauthorized, (await StackApi.GetAsync($"/batches/{batch.Code}", null)).Status);
}
