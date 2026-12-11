Tôi đã đọc repo [Jonnysilverfang/NT548](https://github.com/Jonnysilverfang/NT548), nhánh `main`, tại commit `693d31c`.

**NT548 là đồ án DevSecOps triển khai microservices trên AWS. Phần hạ tầng và CI/CD được đầu tư khá đầy đủ cho lab; chức năng ứng dụng hiện còn ở mức demo.** Đánh giá này dựa trên mã nguồn, chưa xác minh môi trường AWS đang chạy.

Ứng dụng gồm bốn dịch vụ:

| Thành phần | Công nghệ | Chức năng hiện có |
|---|---|---|
| Frontend | HTML/CSS/JavaScript, Nginx | Đăng nhập, hiển thị sản phẩm và đơn hàng |
| User Service | Node.js/Express, cổng 5001 | Kiểm tra tài khoản quản trị, cấp JWT |
| Product Service | Python/Flask, cổng 5002 | Kiểm tra JWT, trả danh sách/chi tiết sản phẩm |
| Order Service | Node.js/Express, cổng 5003 | Kiểm tra JWT, trả danh sách/chi tiết đơn hàng |

Trên AWS, các container chạy bằng **ECS Fargate**; **ALB** nhận và phân phối yêu cầu; **ECR** lưu Docker image; **Terraform** quản lý hạ tầng; **CodePipeline/CodeBuild** thực hiện CI/CD. Cấu hình được tách thành `shared`, `dev`, `prod`. [Nguồn: README](https://github.com/Jonnysilverfang/NT548/blob/main/README.md)

Điểm tôi đánh giá tốt:

- **Quy trình triển khai có kiểm soát:** unit test, quét lỗ hổng image, kiểm tra Terraform bằng Checkov; PROD có phê duyệt riêng cho hạ tầng và ứng dụng.
- **DEV có môi trường tạm:** tạo dịch vụ để kiểm thử rồi chạy bước dọn dẹp, phù hợp mục tiêu tiết kiệm tài nguyên lab.
- **Có cơ chế vận hành cơ bản:** health check, CloudWatch Logs, Secrets Manager cho PROD và ECS deployment circuit breaker để rollback khi triển khai không ổn định. [Pipeline PROD](https://github.com/Jonnysilverfang/NT548/blob/main/terraform/environments/prod/main.tf) · [Cấu hình ECS](https://github.com/Jonnysilverfang/NT548/blob/main/terraform/modules/ecs/main.tf)

Những điểm cần cải thiện đáng chú ý:

| Điểm | Nhận xét |
|---|---|
| **Dữ liệu chưa được lưu thực** | Có MySQL trong Compose, nhưng backend chưa kết nối database; sản phẩm và đơn hàng là mảng cố định. Chưa có chức năng tạo đơn hàng. [Product](https://github.com/Jonnysilverfang/NT548/blob/main/be-product-service/app.py) · [Order](https://github.com/Jonnysilverfang/NT548/blob/main/be-order-service/server.js) |
| **Cấu hình phục vụ lab** | ALB mặc định HTTP, mỗi PROD service mặc định một task. Cần HTTPS và nhiều bản sao dịch vụ nếu muốn tăng độ an toàn, khả năng chịu lỗi. [ALB](https://github.com/Jonnysilverfang/NT548/blob/main/terraform/modules/alb/main.tf) · [Biến PROD](https://github.com/Jonnysilverfang/NT548/blob/main/terraform/environments/prod/variables.tf) |
| **DEV chưa được cách ly chặt** | Script DEV dùng JWT secret cố định và tài khoản demo. Cookie `nt548-test=true` chỉ chọn tuyến DEV, không phải cơ chế hạn chế truy cập. [Script triển khai DEV](https://github.com/Jonnysilverfang/NT548/blob/main/scripts/dev-ephemeral-deploy.sh) |
| **Giao diện có thể che khuất lỗi API** | Khi gặp lỗi mạng hoặc một số lỗi API, giao diện chuyển sang dữ liệu mẫu. Có nhãn thông báo, nhưng nhìn thấy bảng dữ liệu chưa chứng minh backend hoạt động đúng. [Frontend](https://github.com/Jonnysilverfang/NT548/blob/main/frontend/src/app.js) |
| **Security gate cần kiểm tra đúng lượt chạy** | Lambda kiểm tra bốn image cùng tag, nhưng chưa đối chiếu tag đó với commit của lượt pipeline đang chờ duyệt. Nên bổ sung kiểm tra này để tránh rủi ro từ sự kiện đến trễ. [Lambda gate](https://github.com/Jonnysilverfang/NT548/blob/main/lambda/security_gate/index.py) |

Sơ đồ dưới đây mô tả **luồng hoạt động của người dùng trên AWS**. ALB định tuyến API trực tiếp tới backend tương ứng.

```mermaid
flowchart TD
    A["Mở website: ALB → Nginx → giao diện"] --> B["Gửi thông tin đăng nhập qua ALB tới User Service"]
    B --> C{"Thông tin hợp lệ?"}
    C -->|Không| D["Hiển thị lỗi đăng nhập"]
    D --> B
    C -->|Có| E["Nhận JWT và lưu trong sessionStorage"]
    E --> F["Gọi API qua ALB, kèm Bearer JWT"]

    F --> G{"Đường dẫn API"}
    G -->|/api/products| H["Product Service"]
    G -->|/api/orders| I["Order Service"]

    H --> J{"Backend kiểm tra JWT"}
    I --> J
    J -->|Không hợp lệ hoặc hết hạn| K["Trả HTTP 401, yêu cầu đăng nhập lại"]
    K --> B
    J -->|Hợp lệ| L["Đọc dữ liệu mẫu và trả JSON"]
    L --> M["Giao diện hiển thị kết quả"]
```

User Service cấp token; Product và Order tự kiểm tra token bằng khóa dùng chung. **Luồng hiện tại chưa truy vấn database.**

Còn đây là **luồng CI/CD**, phần trọng tâm của đồ án. Hai nhánh `dev` và `main` kích hoạt hai pipeline độc lập. [Cấu hình DEV](https://github.com/Jonnysilverfang/NT548/blob/main/terraform/environments/dev/main.tf) · [Cấu hình PROD](https://github.com/Jonnysilverfang/NT548/blob/main/terraform/environments/prod/main.tf)

```mermaid
flowchart TD
    A["Push code lên GitHub"] --> B["CodeConnections kích hoạt CodePipeline"]
    B --> C{"Nhánh nào?"}

    C -->|dev| D["Unit test, build 4 image, push ECR"]
    D --> E["ECR scan → EventBridge → Lambda"]
    E --> F{"Cả 4 image không có HIGH hoặc CRITICAL?"}
    F -->|Không đạt| X["Dừng pipeline"]
    F -->|Đạt| G["Triển khai ECS DEV tạm thời"]
    G --> H["Smoke test qua cookie nt548-test=true"]
    H --> I["Chạy cleanup trong post_build"]

    C -->|main| J["Terraform fmt, validate, Checkov và plan"]
    J --> K{"Phê duyệt hạ tầng?"}
    K -->|Từ chối| X
    K -->|Đồng ý| L["Apply đúng plan đã duyệt"]
    L --> M["Unit test, build image và ECR scan"]
    M --> N{"Scan đạt và ứng dụng được duyệt?"}
    N -->|Không đạt hoặc từ chối| X
    N -->|Đạt và đồng ý| O["Rolling deployment 4 dịch vụ PROD"]
```

Với mục tiêu hoàn thiện bài lab, tôi sẽ ưu tiên **làm rõ dữ liệu demo trên giao diện, sửa kiểm tra commit ở security gate và kiểm thử đầy đủ luồng đăng nhập → sản phẩm → đơn hàng**. Nếu mở rộng thành ứng dụng thực tế, bước tiếp theo là kết nối database và bổ sung nghiệp vụ tạo, cập nhật đơn hàng.
