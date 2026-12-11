# Lot 8: Docker image of the API (src/Traceability.Api).
# The build context is the repository root, because the API needs src/Traceability.Data.
# Two stages: "build" compiles with the SDK image; "final" holds only the runtime
# and the published API, which makes the image smaller.
# No secret is written here: the connection string is given when the container starts
# (environment variable ConnectionStrings__Default).
# Lot 15: the base images are pinned by version tag and by digest (sha256), so the build
# always uses the same images. Dependabot proposes the updates.

FROM mcr.microsoft.com/dotnet/sdk:10.0.405@sha256:aff8e56307cc2389d1b07d60a2d9512402361d445be6e24630e1edf89ae50bcd AS build
WORKDIR /src

# Copy the project files and their lock files first and restore the packages: Docker keeps this step
# in its cache as long as the package list does not change. Lot 17b: the restore runs in locked mode,
# so the image gets exactly the packages recorded in the lock files, or the build fails.
COPY src/Traceability.Api/Traceability.Api.csproj src/Traceability.Api/packages.lock.json src/Traceability.Api/
COPY src/Traceability.Data/Traceability.Data.csproj src/Traceability.Data/packages.lock.json src/Traceability.Data/
RUN dotnet restore src/Traceability.Api/Traceability.Api.csproj --locked-mode

# Then copy the code and publish the API.
COPY src/ src/
RUN dotnet publish src/Traceability.Api/Traceability.Api.csproj -c Release -o /app/publish --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:10.0.15@sha256:446dbac5f41166b69462c29c109999b5bfc893993c4fe112cfe4a25e953272c5 AS final
WORKDIR /app
COPY --from=build /app/publish .

# Do not run as an administrator: the .NET images provide the user "app".
USER app

# The .NET images listen on port 8080 by default (HTTP only; HTTPS is not set up here).
EXPOSE 8080
ENTRYPOINT ["dotnet", "Traceability.Api.dll"]
