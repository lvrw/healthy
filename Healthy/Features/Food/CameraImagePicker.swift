import SwiftUI
import UIKit
import AVFoundation

/// 相机 / 相册选择器。用 UIImagePickerController 桥接，返回选中的 UIImage。
/// 模拟器没有摄像头，相机按钮会自动禁用，避免运行时崩溃。
struct CameraImagePicker: UIViewControllerRepresentable {
    enum Source {
        case camera
        case photoLibrary
    }

    let source: Source
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        switch source {
        case .camera:
            // 只判 isSourceTypeAvailable（硬件）不够：授权被拒时弹出的是空白相机。
            // 这里兜底拦截 denied/restricted，交给 coordinator 弹出「去系统设置」引导。
            let status = AVCaptureDevice.authorizationStatus(for: .video)
            switch status {
            case .denied, .restricted:
                context.coordinator.showCameraDeniedAlert(on: picker)
            default:
                picker.sourceType = .camera
            }
        case .photoLibrary:
            picker.sourceType = .photoLibrary
        }
        picker.allowsEditing = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onImage: onImage) { dismiss() }
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onImage: (UIImage) -> Void
        let onFinish: () -> Void

        init(onImage: @escaping (UIImage) -> Void, onFinish: @escaping () -> Void) {
            self.onImage = onImage
            self.onFinish = onFinish
        }

        /// 相机授权被拒时，在 picker 上弹出引导：去系统设置开启，或改用相册。
        func showCameraDeniedAlert(on picker: UIImagePickerController) {
            let alert = UIAlertController(
                title: "相机权限未开启",
                message: "请到「系统设置 → 隐私与安全性 → 相机」为本 App 开启，或改用相册选图。",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "去系统设置", style: .default) { _ in
                Task { @MainActor in
                    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    UIApplication.shared.open(url)
                }
            })
            alert.addAction(UIAlertAction(title: "改用相册", style: .default) { [weak picker] _ in
                picker?.sourceType = .photoLibrary
            })
            alert.addAction(UIAlertAction(title: "取消", style: .cancel) { [weak self] _ in
                self?.onFinish()
            })
            // 延迟一帧，确保 picker 已进入视图层级再 present。
            DispatchQueue.main.async {
                picker.present(alert, animated: true)
            }
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let image = info[.editedImage] as? UIImage
                ?? info[.originalImage] as? UIImage
            if let image {
                onImage(image)
            }
            onFinish()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish()
        }
    }
}
