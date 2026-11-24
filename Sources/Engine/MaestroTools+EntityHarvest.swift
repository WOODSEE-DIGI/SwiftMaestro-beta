import Foundation
import MLXLMCommon
import SwiftMaestroKit

// MARK: - Entity Harvest Tool
//
// One tool that queries Wikidata (identity + SPARQL position timeline) and
// OpenCorporates (legal entity + officers) for the same subject, then records
// the combined result as OSINT profile findings. Unlike the other OSINT tools
// this is HTTP-only — no local executable or Settings path is involved.

extension MaestroTools {

    static func registerEntityHarvestTools() async {
        await ToolRegistry.shared.register([
            ToolDefinition(
                name: "entity_harvest",
                spec: entityHarvestSpec,
                category: ToolCategory.osint.rawValue,
                handler: { call in await entityHarvest(call) }),
        ])
    }

    private static var entityHarvestSpec: ToolSpec {
        rawSpec("entity_harvest",
            "Harvest one subject from Wikidata and OpenCorporates and return a "
            + "combined set of OSINT findings. Wikidata supplies identity, party, "
            + "occupation, positions held (with start/end dates via SPARQL), "
            + "websites and social handles. OpenCorporates supplies registered "
            + "companies, status, jurisdiction and officers/directorships. Use "
            + "this for public figures, politicians, staffers, lobbyists and "
            + "companies — not private individuals. OpenCorporates is skipped "
            + "with a clear error if the opencorporates-api secret is not set.",
            properties: [
                "query": ["type": "string",
                          "description": "Person or company name to investigate."],
                "kind": ["type": "string",
                         "description": "'person', 'company', or 'auto' (default). 'person' also searches OpenCorporates officers."],
                "jurisdiction": ["type": "string",
                                 "description": "Optional OpenCorporates jurisdiction code, e.g. au, gb, us_de."],
                "auto_record": ["type": "boolean",
                                "description": "Optional override for auto-recording findings to the OSINT profile."],
            ], required: ["query"])
    }

    private struct EntityHarvestArgs: Decodable {
        let query: String?
        let kind: String?
        let jurisdiction: String?
        let auto_record: LenientBool?
        let agent_id: String?
    }

    private static func entityHarvest(_ call: ToolCall) async -> String {
        guard let args = decodeArgs(call, as: EntityHarvestArgs.self) else {
            return errorJSON("could not parse arguments")
        }
        let query = args.query?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !query.isEmpty else { return errorJSON("provide a 'query' name") }
        guard let agentID = args.agent_id, let agentUUID = UUID(uuidString: agentID) else {
            return errorJSON("agent_id unavailable")
        }

        let result = await EntityHarvestService.shared.harvest(
            query: query, kind: args.kind, jurisdiction: args.jurisdiction)
        let findings = harvestFindings(result)

        let config = ExternalOSINTToolConfig.load()
        let shouldRecord = args.auto_record?.value ?? config.autoRecordFindings
        if shouldRecord, !findings.isEmpty {
            await ExternalOSINTToolService.shared.record(
                findings: findings, forAgent: agentUUID)
        }

        let entitySummaries: [[String: Any]] = result.sources.flatMap(\.entities).map { entity in
            [
                "source": entity.source,
                "id": entity.id,
                "name": entity.name,
                "description": entity.description ?? NSNull(),
                "url": entity.url ?? NSNull(),
                "attributes": entity.attributes.map { attribute in
                    [
                        "label": attribute.label,
                        "value": attribute.value,
                        "url": attribute.url ?? NSNull(),
                    ] as [String: Any]
                },
            ] as [String: Any]
        }

        return jsonString([
            "success": true,
            "query": result.query,
            "sources": result.sources.map { source in
                [
                    "source": source.source,
                    "ok": source.ok,
                    "error": source.error ?? NSNull(),
                    "entities": source.entities.count,
                ] as [String: Any]
            },
            "entities": entitySummaries,
            "findings": findings.map(findingDict),
            "findings_recorded": shouldRecord ? findings.count : 0,
        ])
    }

    /// Merge both sources into findings with one dedupe pass. Repeated runs
    /// still record duplicates elsewhere in the store (it has no dedupe), so
    /// the model/user is expected to review through the OSINT profile panel.
    private static func harvestFindings(
        _ result: EntityHarvestResult
    ) -> [OSINTProfileFinding] {
        var seen: Set<String> = []
        var output: [OSINTProfileFinding] = []

        for source in result.sources {
            for entity in source.entities {
                func add(
                    _ type: OSINTEntityType, _ rawValue: String,
                    _ label: String?, _ url: String?
                ) {
                    let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !value.isEmpty else { return }
                    let key = "\(source.source)|\(type.rawValue)|\(value.lowercased())"
                    guard seen.insert(key).inserted else { return }
                    output.append(OSINTProfileFinding(
                        entityType: type,
                        value: value,
                        label: label,
                        source: source.source,
                        sourceURL: url,
                        confidence: source.source == "opencorporates" ? .high : .medium,
                        notes: nil))
                }

                add(.name, entity.name, nil, entity.url)
                if let description = entity.description {
                    add(.other, description, "Description", entity.url)
                }
                for attribute in entity.attributes {
                    let type: OSINTEntityType
                    switch attribute.label {
                    case "Official website", "X / Twitter", "Facebook",
                         "Instagram", "Registry record":
                        type = .website
                    case "Political party", "Affiliation", "Member of", "Company":
                        type = .organization
                    case "Position held", "Occupation":
                        type = .relationship
                    case "Registered address", "Administrative area":
                        type = .address
                    default:
                        type = .other
                    }
                    add(type, attribute.value, attribute.label,
                        attribute.url ?? entity.url)
                }
            }
        }
        return output
    }
}
