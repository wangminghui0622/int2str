package change

import (
	"fmt"
	"strconv"
)

var Base62Chars = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"

// 固定10位长度
const FixedLength = 10

// 10位Base62编码空间（首字符不为'0'）
// 首字符：61种可能（排除'0'），后9位：62^9种可能
// 总容量：61 × 62^9 ≈ 8.26 × 10^17
const MaxBase62Capacity = 61 * 62 * 62 * 62 * 62 * 62 * 62 * 62 * 62 * 62

// 主编码函数 - 兼容5-20位数字，10位固定长度，优化版
func EncodeNumber(num int64) string {
	// 第一步：生成高质量哈希值
	hashValue := generateOptimizedHash(num)

	// 第二步：映射到Base62空间（首字符不为'0'）
	mappedValue := mapToBase62Space(hashValue)

	// 第三步：转换为10位Base62编码（确保首位不为'0'）
	finalCode := toOptimizedBase62(mappedValue, FixedLength)

	return finalCode
}

// 优化的哈希函数 - 使用更好的混合策略
// 基于MurmurHash3的64位变体，针对数字输入优化
func generateOptimizedHash(num int64) uint64 {
	// 获取数字位数
	numStr := strconv.FormatInt(num, 10)
	numLen := len(numStr)

	// 使用大质数进行初始混合
	const m1 uint64 = 0xc6a4a7935bd1e995
	const m2 uint64 = 0x9e3779b97f4a7c15
	const r1 uint64 = 47
	const r2 uint64 = 31

	// 将int64转换为uint64进行处理
	h := uint64(num)

	// 第一层：乘以大质数并混合位数信息
	h ^= uint64(numLen) * m1
	h *= m1
	h ^= h >> r1
	h *= m1

	// 第二层：使用数字的不同部分进行混合
	part1 := uint64(num % 10000)
	part2 := uint64((num / 10000) % 10000)
	part3 := uint64((num / 100000000) % 10000)
	part4 := uint64((num / 1000000000000) % 10000)

	h ^= part1
	h *= m1
	h ^= part2 << 16
	h *= m1
	h ^= part3 << 32
	h *= m1
	h ^= part4 << 48
	h *= m1

	// 第三层：最终混合
	h ^= h >> r2
	h *= m2
	h ^= h >> r1

	// 第四层：添加位数相关的偏移
	h += uint64(numLen) * 0x517cc1b727220a95

	// 第五层：最终扰动
	h ^= h >> 33
	h *= 0xff51afd7ed558ccd
	h ^= h >> 33
	h *= 0xc4ceb9fe1a85ec53
	h ^= h >> 33

	return h
}

// 映射哈希值到Base62编码空间（首字符不为'0'）
// 将uint64值映射到 [0, MaxBase62Capacity) 范围
// MaxBase62Capacity = 61 * 62^9 ≈ 8.26 × 10^17
func mapToBase62Space(hashValue uint64) uint64 {
	// 使用模运算映射到有效空间
	// MaxBase62Capacity = 825762623322076672 (在uint64范围内)
	const base62Capacity uint64 = 825762623322076672

	// 为了更好的分布，使用高位和低位组合
	high := hashValue >> 32
	low := hashValue & 0xFFFFFFFF

	// 组合高位和低位，使用黄金比例常数进行混合
	combined := (high ^ low) * 0x9e3779b9
	combined ^= hashValue // 再次混合原始值

	// 映射到有效空间
	mapped := combined % base62Capacity

	return mapped
}

// 优化的Base62编码 - 直接生成首位不为'0'的编码
// 将值映射到 [0, MaxBase62Capacity) 并直接编码，确保首位不为'0'
// 编码方式：value = firstCharIndex * 62^9 + remainingValue
// 其中 firstCharIndex 范围 [0, 61)，对应字符索引 [1, 61]（排除'0'）
// remainingValue 范围 [0, 62^9)
func toOptimizedBase62(value uint64, length int) string {
	base := uint64(len(Base62Chars))
	result := make([]byte, length)

	// 计算 62^9
	const base9Power uint64 = 62 * 62 * 62 * 62 * 62 * 62 * 62 * 62 * 62 // 62^9 = 13,537,086,546,263,552

	// 分解值：value = firstCharIndex * 62^9 + remainingValue
	remainingValue := value % base9Power        // 后9位的值 [0, 62^9)
	firstCharIndex := (value / base9Power) % 61 // 首字符索引 [0, 61)

	// 首字符索引转换为实际字符索引（1-61，排除'0'）
	result[0] = Base62Chars[firstCharIndex+1] // +1 跳过'0'

	// 从右向左填充后9位
	temp := remainingValue
	for i := length - 1; i >= 1; i-- {
		result[i] = Base62Chars[temp%base]
		temp = temp / base
	}

	return string(result)
}

// 验证函数：检查编码的唯一性和正确性
func ValidateEncoding(numbers []int64) (bool, map[int64]string) {
	usedCodes := make(map[string]int64)
	results := make(map[int64]string)
	allValid := true
	for _, num := range numbers {
		encoded := EncodeNumber(num)
		results[num] = encoded
		// 检查长度
		if len(encoded) != FixedLength {
			fmt.Printf("长度错误: 数字 %d → %s (长度: %d, 期望: %d)\n",
				num, encoded, len(encoded), FixedLength)
			allValid = false
			continue
		}
		// 检查首位
		if encoded[0] == '0' {
			fmt.Printf("首位为0: 数字 %d → %s\n", num, encoded)
			allValid = false
			continue
		}
		// 检查唯一性
		if existingNum, exists := usedCodes[encoded]; exists {
			fmt.Printf("编码冲突: 数字 %d 和 %d 都生成 %s\n", existingNum, num, encoded)
			allValid = false
			continue
		}

		usedCodes[encoded] = num
	}

	return allValid, results
}
