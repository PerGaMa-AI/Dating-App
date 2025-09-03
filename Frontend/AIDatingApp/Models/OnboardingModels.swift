//  OnboardingModels.swift
//  AIDatingApp
//
//  Created by Tab Chao on 8/13/25.
//

import Foundation

struct FormDef: Decodable {
  let version: Int
  let title: String
  let locales: [String]
  let steps: [StepDef]
}

struct UploadConfig: Decodable {
  let accept: [String]?
  let maxFiles: Int?
  let bucket: String?        // 可選：若想由表單指定 bucket
  let pathTemplate: String?  // 可選：例如 "users/{uid}/photos/{uuid}.jpg"
}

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

  // ⬇️ 解析 upload 的 config
  let config: UploadConfig?

  // ⬇️ 支援 "string" 與 {from,to} 兩種 writeTo 形式
  let writeTo: [WriteToDef]?

  var displayTitle: String { question ?? title ?? "" }
}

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

// 支援兩種 writeTo 型別
enum WriteToDef: Decodable {
  case path(String)   // 例如 "profile.mbti"
  case mapping(FromTo)

  struct FromTo: Decodable {
    let from: String  // 例如 "answers" 或 "answers.photo"
    let to: String    // 例如 "persona.interests"
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.singleValueContainer()
    if let s = try? c.decode(String.self) {
      self = .path(s)
      return
    }
    self = .mapping(try c.decode(FromTo.self))
  }
}

