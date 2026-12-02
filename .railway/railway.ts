import { defineRailway, github, project, service } from "railway/iac";
// This repository manages only its own resources in the environment. Other
// repositories export their own partial name.
// See https://docs.railway.com/infrastructure-as-code#multi-repo-projects
export const partial = "OkeyKastet";
export default defineRailway(() => {
  const OkeyKastet = service("OkeyKastet", {
    source: github("BurakcanErek/OkeyKastet", { branch: "prod", upstreamUrl: "https://github.com/BurakcanErek/OkeyKastet" }),
    build: { buildEnvironment: "V3", builder: "DOCKERFILE", dockerfilePath: "Dockerfile", watchPatterns: ["Server/**", "OkeyEngine/Sources/**", "OkeyEngine/Package.swift", "Dockerfile"] },
    healthcheck: "/health",
    healthcheckTimeout: 120,
    replicas: { "europe-west4-drams3a": 1 },
    networking: { privateNetworkEndpoint: "okeykastet" },
  });

  return project("remarkable-commitment", {
    variables: { managed: false },
    resources: [OkeyKastet],
  });
});
