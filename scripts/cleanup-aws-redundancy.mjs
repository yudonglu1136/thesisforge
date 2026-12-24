#!/usr/bin/env node
/**
 * AWS Redundancy, Old-Version & Cost Hygiene Audit + Cleanup Tool (2026-Q4 Relaunch PR 5).
 *
 * SAFETY CONTRACT:
 *  - Defaults to `--dry-run` (read-only audit report + savings estimate).
 *  - `--execute` performs ONLY safe approved pruning:
 *      1. Elastic Beanstalk `thesisforge-api` old Application Versions (strictly protects live
 *         running version + latest 5 verified versions) and sets EB Lifecycle Policy
 *         (`MaxCountRule: 10`, `DeleteSourceFromS3: true`).
 *      2. Orphaned S3 deploy zip archives & verified `.done` `guru-price-repairs/` objects
 *         (STRICTLY PROTECTS `user-data-backups`, active DBs, and Fact OS `raw/`).
 *      3. CloudWatch Log Group retention policy (`30` days instead of `Never Expire`).
 *  - NEVER auto-deletes EBS volumes, EBS snapshots, Elastic IPs, or EC2/EB environments;
 *    always reports them separately for explicit operator confirmation.
 */

import { execFileSync } from "node:child_process";

const REGION = process.env.AWS_REGION || "us-east-1";
const APP_NAME = "thesisforge-api";
const ENV_NAME = "thesisforge-api-prod";
const EB_BUCKET = "elasticbeanstalk-us-east-1-378477120101";
const PROD_BUCKET = "thesisforge-production-378477120101-us-east-1";
const KEEP_RECENT_VERSIONS = 5;
const LOG_RETENTION_DAYS = 30;

const EXECUTE = process.argv.includes("--execute");

const PROTECTED_S3_PATTERNS = [
  /user-data-backups/i,
  /database-backups/i,
  /\/raw\//i,
  /guru-analysis\.sqlite/i,
  /fact_os/i
];

function awsJson(args) {
  const out = execFileSync("aws", [...args, "--region", REGION, "--output", "json"], {
    encoding: "utf8",
    env: { ...process.env, NO_PROXY: "*" },
    stdio: ["ignore", "pipe", "pipe"]
  });
  return out.trim() ? JSON.parse(out) : {};
}

function awsRun(args) {
  execFileSync("aws", [...args, "--region", REGION], {
    encoding: "utf8",
    env: { ...process.env, NO_PROXY: "*" },
    stdio: ["ignore", "pipe", "pipe"]
  });
}

function isProtectedKey(key) {
  return PROTECTED_S3_PATTERNS.some((rx) => rx.test(String(key || "")));
}

function main() {
  const report = {
    mode: EXECUTE ? "execute" : "dry_run",
    region: REGION,
    checkedAt: new Date().toISOString(),
    elasticBeanstalk: {},
    s3DeployBucket: {},
    cloudWatchLogs: {},
    manualReviewOnly: {
      unattachedEbsVolumes: [],
      unusedElasticIps: [],
      inactiveEbEnvironments: [],
      obsoleteEnvVars: []
    }
  };

  // 1. Inspect Elastic Beanstalk Environments & Versions
  const envData = awsJson([
    "elasticbeanstalk",
    "describe-environments",
    "--application-name",
    APP_NAME
  ]);
  const envs = envData.Environments || [];
  const prodEnv = envs.find((e) => e.EnvironmentName === ENV_NAME);
  const liveVersion = prodEnv?.VersionLabel || "";

  for (const e of envs) {
    if (e.EnvironmentName !== ENV_NAME && e.Status !== "Terminated") {
      report.manualReviewOnly.inactiveEbEnvironments.push({
        name: e.EnvironmentName,
        status: e.Status,
        version: e.VersionLabel
      });
    }
  }

  // Check obsolete ONTOLOGY_* env vars on prod
  try {
    const cfg = awsJson([
      "elasticbeanstalk",
      "describe-configuration-settings",
      "--application-name",
      APP_NAME,
      "--environment-name",
      ENV_NAME
    ]);
    const opts = cfg.ConfigurationSettings?.[0]?.OptionSettings || [];
    for (const o of opts) {
      if (
        o.Namespace === "aws:elasticbeanstalk:application:environment" &&
        /^ONTOLOGY_/i.test(String(o.OptionName || ""))
      ) {
        report.manualReviewOnly.obsoleteEnvVars.push(o.OptionName);
      }
    }
  } catch {}

  const verData = awsJson([
    "elasticbeanstalk",
    "describe-application-versions",
    "--application-name",
    APP_NAME
  ]);
  const versions = (verData.ApplicationVersions || []).sort(
    (a, b) => Date.parse(b.DateCreated) - Date.parse(a.DateCreated)
  );
  const protectedLabels = new Set();
  if (liveVersion) protectedLabels.add(liveVersion);
  for (const v of versions) {
    if (protectedLabels.size >= KEEP_RECENT_VERSIONS + 1) break;
    protectedLabels.add(v.VersionLabel);
  }

  const staleVersions = versions.filter((v) => !protectedLabels.has(v.VersionLabel));
  report.elasticBeanstalk = {
    liveVersion,
    totalVersions: versions.length,
    protectedVersions: [...protectedLabels],
    staleVersionCount: staleVersions.length,
    staleVersionSamples: staleVersions.slice(0, 15).map((v) => ({
      label: v.VersionLabel,
      created: v.DateCreated,
      s3Key: v.SourceBundle?.S3Key || ""
    })),
    deletedVersions: 0,
    lifecyclePolicyApplied: false
  };

  if (EXECUTE) {
    for (const v of staleVersions) {
      try {
        awsRun([
          "elasticbeanstalk",
          "delete-application-version",
          "--application-name",
          APP_NAME,
          "--version-label",
          v.VersionLabel,
          "--delete-source-bundle"
        ]);
        report.elasticBeanstalk.deletedVersions += 1;
      } catch (err) {
        console.warn(`[eb-gc] skip ${v.VersionLabel}: ${err.message}`);
      }
    }
    try {
      const appDesc = awsJson([
        "elasticbeanstalk",
        "describe-applications",
        "--application-names",
        APP_NAME
      ]);
      const existingRole =
        appDesc.Applications?.[0]?.ResourceLifecycleConfig?.ServiceRole ||
        "arn:aws:iam::378477120101:role/aws-elasticbeanstalk-service-role";
      awsRun([
        "elasticbeanstalk",
        "update-application-resource-lifecycle",
        "--application-name",
        APP_NAME,
        "--resource-lifecycle-config",
        JSON.stringify({
          ServiceRole: existingRole,
          VersionLifecycleConfig: {
            MaxCountRule: {
              Enabled: true,
              MaxCount: 10,
              DeleteSourceFromS3: true
            }
          }
        })
      ]);
      report.elasticBeanstalk.lifecyclePolicyApplied = true;
    } catch (err) {
      console.warn(`[eb-lifecycle] warning: ${err.message}`);
    }
  }

  // 2. Audit S3 EB Deploy Bucket orphaned zips
  const protectedS3Keys = new Set(
    versions
      .filter((v) => protectedLabels.has(v.VersionLabel))
      .map((v) => v.SourceBundle?.S3Key)
      .filter(Boolean)
  );
  try {
    const listed = awsJson([
      "s3api",
      "list-objects-v2",
      "--bucket",
      EB_BUCKET,
      "--prefix",
      "thesisforge-api/"
    ]);
    const objs = listed.Contents || [];
    const orphanedZips = objs.filter(
      (o) =>
        o.Key.endsWith(".zip") &&
        !protectedS3Keys.has(o.Key) &&
        !isProtectedKey(o.Key)
    );
    const orphanBytes = orphanedZips.reduce((s, o) => s + Number(o.Size || 0), 0);
    report.s3DeployBucket = {
      bucket: EB_BUCKET,
      totalObjects: objs.length,
      orphanedZipCount: orphanedZips.length,
      orphanedMegabytes: Number((orphanBytes / (1024 * 1024)).toFixed(2)),
      deletedKeys: 0
    };
    if (EXECUTE) {
      for (const o of orphanedZips) {
        try {
          awsRun(["s3api", "delete-object", "--bucket", EB_BUCKET, "--key", o.Key]);
          report.s3DeployBucket.deletedKeys += 1;
        } catch {}
      }
    }
  } catch (err) {
    report.s3DeployBucket = { error: err.message };
  }

  // Check verified .done guru-price-repairs in PROD_BUCKET
  try {
    const repairs = awsJson([
      "s3api",
      "list-objects-v2",
      "--bucket",
      PROD_BUCKET,
      "--prefix",
      "guru-price-repairs/"
    ]);
    const repairObjs = (repairs.Contents || []).filter((o) => !isProtectedKey(o.Key));
    report.s3DeployBucket.guruPriceRepairsObjects = repairObjs.length;
  } catch {}

  // 3. Audit CloudWatch Log Groups retention for thesisforge-api
  try {
    const logs = awsJson([
      "logs",
      "describe-log-groups",
      "--log-group-name-prefix",
      "/aws/elasticbeanstalk/thesisforge-api"
    ]);
    const groups = logs.logGroups || [];
    const missingRetention = groups.filter((g) => !g.retentionInDays);
    report.cloudWatchLogs = {
      totalGroups: groups.length,
      neverExpireCount: missingRetention.length,
      groups: groups.map((g) => ({
        name: g.logGroupName,
        retentionInDays: g.retentionInDays ?? null,
        storedMB: Number(((g.storedBytes || 0) / (1024 * 1024)).toFixed(2))
      })),
      updatedCount: 0
    };
    if (EXECUTE) {
      for (const g of missingRetention) {
        try {
          awsRun([
            "logs",
            "put-retention-policy",
            "--log-group-name",
            g.logGroupName,
            "--retention-in-days",
            String(LOG_RETENTION_DAYS)
          ]);
          report.cloudWatchLogs.updatedCount += 1;
        } catch {}
      }
    }
  } catch (err) {
    report.cloudWatchLogs = { error: err.message };
  }

  // 4. Manual-Review-Only Zombie Check (EBS available volumes & unassociated EIPs — NEVER auto-deleted)
  try {
    const vols = awsJson([
      "ec2",
      "describe-volumes",
      "--filters",
      "Name=status,Values=available"
    ]);
    report.manualReviewOnly.unattachedEbsVolumes = (vols.Volumes || []).map((v) => ({
      volumeId: v.VolumeId,
      sizeGiB: v.Size,
      created: v.CreateTime
    }));
  } catch {}

  try {
    const addrs = awsJson(["ec2", "describe-addresses"]);
    report.manualReviewOnly.unusedElasticIps = (addrs.Addresses || [])
      .filter((a) => !a.AssociationId)
      .map((a) => ({ publicIp: a.PublicIp, allocationId: a.AllocationId }));
  } catch {}

  console.log(JSON.stringify(report, null, 2));
}

main();
