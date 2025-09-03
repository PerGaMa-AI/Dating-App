//
//  OnboardingModels.swift
//  AIDatingApp
//
//  Created by Tab Chao on 8/13/25.
//

import Foundation

// MARK: - Top-level form definition

struct FormDef: Decodable {
  let version: Int
  let title: String
  let locales: [String]
  let steps: [StepDef]

  private enum CodingKeys: String, CodingKey { case version, title, locales, steps }

  /// 耐用解碼：缺省就給預設值，避免文件少欄位直接解碼失敗
  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    version = (try? c.decode(Int.self, forKey: .version)) ?? 1
    title   = (try? c.decode(String.self, forKey: .title)) ?? "Onboarding"
    locales = (try? c.decode([String].self, forKey: .locales)) ?? ["en"]
    steps   = (try? c.decode([StepDef].self, forKey: .steps)) ?? []
  }

  /// 供程式內建 fallback 使用
  init(version: Int, title: String, locales: [String], steps: [StepDef]) {
    self.version = version
    self.title = title
    self.locales = locales
    self.steps = steps
  }
}

// MARK: - Step definition

struct StepDef: Decodable, Identifiable {
  let id: String
  let type: StepType
  let title: String?
  let description: String?
  let question: String?
  let options: [OptionDef]?
  let placeholder: String?
  let required: Bool?
  let validation: [String:Int]?
  let next: String?

  /// 此步驟的上傳設定（可選）
  let upload: UploadConfig?

  /// 舊碼相容：讓 step.config 等同於 step.upload
  var config: UploadConfig? { upload }

  /// 寫入規則（支援 .mapping / .path）
  /// 例：["profile.age"] 或 [{"path":"profile.age"}] 或 [{"mapping":{"from":"answers.nickname"}}]
  let writeTo: [WriteRule]?

  /// UI 顯示用
  var displayTitle: String { question ?? title ?? "" }

  private enum CodingKeys: String, CodingKey {
    case id, type, title, description, question, options, placeholder, required, validation, next
    case upload, config, writeTo
  }

  /// 耐用解碼：同時支援 "upload" 與 "config" 鍵名
  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id          = try c.decode(String.self, forKey: .id)
    type        = try c.decode(StepType.self, forKey: .type)
    title       = try? c.decode(String.self, forKey: .title)
    description = try? c.decode(String.self, forKey: .description)
    question    = try? c.decode(String.self, forKey: .question)
    options     = try? c.decode([OptionDef].self, forKey: .options)
    placeholder = try? c.decode(String.self, forKey: .placeholder)
    required    = try? c.decode(Bool.self, forKey: .required)
    validation  = try? c.decode([String:Int].self, forKey: .validation)
    next        = try? c.decode(String.self, forKey: .next)

    // 支援 "upload" 或 "config" 任一鍵名
    if let u = try? c.decode(UploadConfig.self, forKey: .upload) {
      upload = u
    } else if let u = try? c.decode(UploadConfig.self, forKey: .config) {
      upload = u
    } else {
      upload = nil
    }

    writeTo = try? c.decode([WriteRule].self, forKey: .writeTo)
  }

  // ✅ 手動提供成員初始化器（給程式碼直接 new，例如 fallbackSteps）
  init(
    id: String,
    type: StepType,
    title: String? = nil,
    description: String? = nil,
    question: String? = nil,
    options: [OptionDef]? = nil,
    placeholder: String? = nil,
    required: Bool? = nil,
    validation: [String:Int]? = nil,
    next: String? = nil,
    upload: UploadConfig? = nil,
    writeTo: [WriteRule]? = nil
  ) {
    self.id = id
    self.type = type
    self.title = title
    self.description = description
    self.question = question
    self.options = options
    self.placeholder = placeholder
    self.required = required
    self.validation = validation
    self.next = next
    self.upload = upload
    self.writeTo = writeTo
  }
}

// MARK: - Write rules (for PayloadBuilder)

/// 寫入規則：
/// - .path("profile.age") 會把值寫到 {"profile": {"age": ...}}
/// - .mapping(from: "answers")         → {"answers": value}
/// - .mapping(from: "answers.nickname")→ {"answers": {"nickname": value}}
enum WriteRule: Decodable {
  case mapping(WriteMapping)
  case path(String)

  private enum CodingKeys: String, CodingKey { case mapping, path, type, from }

  init(from decoder: Decoder) throws {
    // 1) 若是單一字串 → 視為 path
    if let single = try? decoder.singleValueContainer(),
       let s = try? single.decode(String.self) {
      self = .path(s)
      return
    }

    // 2) 物件
    let c = try decoder.container(keyedBy: CodingKeys.self)

    // 2a) {"mapping": {...}}
    if let mapping = try? c.decode(WriteMapping.self, forKey: .mapping) {
      self = .mapping(mapping)
      return
    }

    // 2b) {"path":"..."}
    if let p = try? c.decode(String.self, forKey: .path) {
      self = .path(p)
      return
    }

    // 2c) 備援格式：{"type":"mapping","from":"answers.xxx"} 或 {"type":"path","path":"..."}
    if let type = try? c.decode(String.self, forKey: .type) {
      if type == "mapping" {
        let from = try c.decode(String.self, forKey: .from)
        self = .mapping(WriteMapping(from: from))
        return
      } else if type == "path" {
        let p = try c.decode(String.self, forKey: .path)
        self = .path(p)
        return
      }
    }

    throw DecodingError.dataCorrupted(.init(
      codingPath: decoder.codingPath,
      debugDescription: "Invalid WriteRule"
    ))
  }
}

struct WriteMapping: Decodable {
  let from: String   // "answers" 或 "answers.nickname"
}

// MARK: - Options, step types, upload config

struct OptionDef: Decodable, Identifiable {
  var id: String { value }
  let value: String
  let label: String
}

enum StepType: String, Decodable {
  case intro
  case choice
  case text
  case textarea
  case number
  case upload
  case finish
  case singleSelect = "single-select"
  case multiSelect  = "multi-select"
}

struct UploadConfig: Decodable {
  let accept: [String]?
  let maxFiles: Int?
  let bucket: String?
  let pathTemplate: String?  // 例如 "users/{uid}/photos/{uuid}.jpg"

  private enum CodingKeys: String, CodingKey { case accept, maxFiles, bucket, pathTemplate }

  /// 容錯：`accept` 既可為單字串（"image/*"），也可為陣列
  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)

    if let single = try? c.decode(String.self, forKey: .accept) {
      accept = [single]
    } else {
      accept = try? c.decode([String].self, forKey: .accept)
    }

    maxFiles = try? c.decode(Int.self, forKey: .maxFiles)
    bucket = try? c.decode(String.self, forKey: .bucket)
    pathTemplate = try? c.decode(String.self, forKey: .pathTemplate)
  }
}

