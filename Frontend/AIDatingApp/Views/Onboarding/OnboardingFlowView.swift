//
//  OnboardingFlowView.swift
//  AIDatingApp
//
//  Created by Tab Chao on 8/13/25.
//

import SwiftUI
import PhotosUI
import UIKit

struct OnboardingFlowView: View {
  @EnvironmentObject private var gate: AppGateVM
  @StateObject private var vm = OnboardingViewModel()

  var body: some View {
    NavigationStack {
      Group {
        if let step = vm.currentStep() {
          StepRenderer(step: step, vm: vm) { ans in
            Task { await vm.submit(step: step, answers: ans) }
          } onFinish: {
            Task {
              let chatId = await vm.finish()
              print("🎉 chatId:", chatId ?? "nil")
              await MainActor.run {
                if let cid = chatId, !cid.isEmpty { gate.pinnedAIChatId = cid }
                gate.shouldShowOnboarding = false
              }
            }
          }
        } else if vm.form != nil {
          VStack(spacing: 12) {
            Text("All done!").font(.title2).bold()
            Text("You can now go to chat.")
            Button("Open Chat") { gate.shouldShowOnboarding = false }
              .buttonStyle(.borderedProminent)
          }
        } else {
          ProgressView("Loading form…")
        }
      }
      .padding()
      .navigationTitle("Onboarding")
      .task { await vm.boot() }
      // 原本的表單錯誤
      .alert("Error",
             isPresented: Binding(get: { vm.errorText != nil },
                                  set: { _ in vm.errorText = nil })) {
        Button("OK", role: .cancel) { vm.errorText = nil }
      } message: {
        Text(vm.errorText ?? "")
      }
      // 新增：Email/Password 連結錯誤
      .alert("Account Linking Error",
             isPresented: Binding(get: { vm.linkError != nil },
                                  set: { _ in vm.linkError = nil })) {
        Button("OK", role: .cancel) { vm.linkError = nil }
      } message: {
        Text(vm.linkError ?? "")
      }
    }
  }
}

// MARK: - StepRenderer（統一呼叫 buildAnswersPayload）
struct StepRenderer: View {
  let step: StepDef
  @ObservedObject var vm: OnboardingViewModel
  let onNext: ([String:Any]) -> Void
  let onFinish: () -> Void

  @State private var singleValue: String = ""
  @State private var multiValues: Set<String> = []
  @State private var textValue: String = ""
  @State private var numberValue: String = ""

  // 🔽 新增：帳號建立（Email/Password）用的本地狀態
  @State private var emailValue: String = ""
  @State private var passwordValue: String = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      if !step.displayTitle.isEmpty { Text(step.displayTitle).font(.title2).bold() }
      if let desc = step.description { Text(desc).foregroundStyle(.secondary) }

      // 🔽 特殊步驟：用來把匿名帳號連結成 Email/Password（保留 UID）
      // 依你的表單實際 step id 調整條件（例如 "account", "email", ...）
      if step.id == "signup_email" {
        VStack(alignment: .leading, spacing: 12) {
          TextField("Email", text: $emailValue)
            .textInputAutocapitalization(.never)
            .keyboardType(.emailAddress)
            .autocorrectionDisabled()
            .textFieldStyle(.roundedBorder)

          SecureField("Password (min 6 chars)", text: $passwordValue)
            .textFieldStyle(.roundedBorder)

          Button {
            vm.linkAnonymousToEmail(email: emailValue, password: passwordValue, reserve: true)
            // 連結成功後，監聽 isLinking -> false 且 linkError == nil 再前進。
            // 這裡直接用一個簡單的延遲檢查，也可以換成 onReceive 或其他機制。
            Task { @MainActor in
              // 輕量輪詢：最多等 2 秒（20 次 * 0.1s）
              for _ in 0..<20 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if !vm.isLinking && vm.linkError == nil {
                  // 把 email 也一併寫回這一步的答案（可依你的 schema 調整 key）
                  let payload = buildAnswersPayload(for: step, userValue: [
                    "email": emailValue,
                    "linked": true
                  ])
                  onNext(payload)
                  break
                }
              }
            }
          } label: {
            if vm.isLinking {
              ProgressView().frame(maxWidth: .infinity)
            } else {
              Text("Create account & keep my data")
                .frame(maxWidth: .infinity)
            }
          }
          .buttonStyle(.borderedProminent)
          .disabled(vm.isLinking || emailValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || passwordValue.count < 6)

          Button("Skip for now") {
            onNext(buildAnswersPayload(for: step, userValue: ["skipped": true]))
          }
          .disabled(vm.isLinking)
        }

      } else {
        // === 其餘一般步驟 ===
        switch step.type {
        case .intro:
          Button("Get started") {
            onNext(buildAnswersPayload(for: step, userValue: true))
          }
          .buttonStyle(.borderedProminent)

        case .choice, .singleSelect:
          Picker("", selection: $singleValue) {
            ForEach(step.options ?? []) { opt in
              Text(opt.label).tag(opt.value)
            }
          }
          .pickerStyle(.inline)
          Button("Next") {
            onNext(buildAnswersPayload(for: step, userValue: singleValue))
          }
          .buttonStyle(.borderedProminent)
          .disabled((step.required ?? false) && singleValue.isEmpty)

        case .multiSelect:
          List(step.options ?? []) { opt in
            MultipleSelectionRow(
              title: opt.label,
              isSelected: multiValues.contains(opt.value)
            ) {
              if multiValues.contains(opt.value) { multiValues.remove(opt.value) }
              else { multiValues.insert(opt.value) }
            }
          }
          .listStyle(.inset)
          .safeAreaInset(edge: .bottom) {
            Button {
              onNext(buildAnswersPayload(for: step, userValue: Array(multiValues)))
            } label: {
              Text("Next").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled((step.required ?? false) && multiValues.isEmpty)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .background(.ultraThinMaterial)
          }

        case .text:
          TextField(step.placeholder ?? "", text: $textValue)
            .textFieldStyle(.roundedBorder)
          Button("Next") {
            onNext(buildAnswersPayload(for: step, userValue: textValue))
          }
          .buttonStyle(.borderedProminent)
          .disabled((step.required ?? false) && textValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        case .textarea:
          TextEditor(text: $textValue)
            .frame(minHeight: 120)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
          Button("Next") {
            onNext(buildAnswersPayload(for: step, userValue: textValue))
          }
          .buttonStyle(.borderedProminent)
          .disabled((step.required ?? false) && textValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        case .number:
          TextField(step.placeholder ?? "", text: $numberValue)
            .keyboardType(.numberPad)
            .textFieldStyle(.roundedBorder)
          Button("Next") {
            let n = Int(numberValue) ?? 0
            onNext(buildAnswersPayload(for: step, userValue: n))
          }
          .buttonStyle(.borderedProminent)
          .disabled((Int(numberValue) ?? Int.min) < (step.validation?["min"] ?? Int.min))

        case .upload:
          let maxSel = step.config?.maxFiles ?? 3
          UploadStepView(maxSelection: maxSel) { images in
            Task {
              do {
                // ✅ 修正這裡：不再用 bucketURL:，改為 storageBucket: 或預設 init
                let rawBucket = (step.config?.bucket ?? AppConfig.storageBucket)
                  .trimmingCharacters(in: .whitespacesAndNewlines)

                let uploader: PhotoUploadService =
                  rawBucket.isEmpty ? PhotoUploadService()
                                    : PhotoUploadService(storageBucket: rawBucket)

                let refs = try await uploader.upload(images: images, orderStart: 0)

                let encoded: [[String: Any]] = refs.map { r in
                  var d: [String: Any] = [
                    "path": r.path,
                    "w": r.w,
                    "h": r.h,
                    "order": r.order
                  ]
                  if let url = r.url { d["url"] = url }
                  return d
                }
                onNext(buildAnswersPayload(for: step, userValue: encoded))
              } catch {
                print("upload failed:", error)
              }
            }
          }
          Button("Skip for now") {
            onNext(buildAnswersPayload(for: step, userValue: [] as [Any]))
          }

        case .finish:
          Button("Finish") { onFinish() }
            .buttonStyle(.borderedProminent)
        }
      }
    }
  }
}

private struct MultipleSelectionRow: View {
  let title: String
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack {
        Text(title)
        Spacer()
        if isSelected { Image(systemName: "checkmark") }
      }
    }
  }
}

// MARK: - UploadStepView（小型選圖元件）
struct UploadStepView: View {
  let maxSelection: Int
  let onPicked: ([UIImage]) -> Void

  @State private var pickerItems: [PhotosPickerItem] = []
  @State private var pickedImages: [UIImage] = []

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      PhotosPicker(
        "Pick up to \(maxSelection) photos",
        selection: $pickerItems,
        maxSelectionCount: maxSelection,
        matching: .images
      )

      if !pickedImages.isEmpty {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 8) {
            ForEach(pickedImages.indices, id: \.self) { i in
              Image(uiImage: pickedImages[i])
                .resizable()
                .scaledToFill()
                .frame(width: 80, height: 100)
                .clipped()
                .cornerRadius(8)
            }
          }
        }
      }

      Button("Next") { onPicked(pickedImages) }
        .buttonStyle(.borderedProminent)
        .disabled(pickedImages.isEmpty)
    }
    .task(id: pickerItems) {
      var imgs: [UIImage] = []
      for item in pickerItems {
        if let data = try? await item.loadTransferable(type: Data.self),
           let img = UIImage(data: data) {
          imgs.append(img)
        }
      }
      pickedImages = Array(imgs.prefix(maxSelection))
    }
  }
}

